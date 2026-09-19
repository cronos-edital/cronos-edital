import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../db/app_storage.dart';
import '../log_utils.dart';

/// Sistema de licenciamento por dispositivo, sem servidor.
///
/// Como funciona:
/// 1. O app calcula um "hash do dispositivo" (fingerprint best-effort a
///    partir de características do aparelho). O usuário mostra esse hash
///    na tela e envia para você (WhatsApp, e-mail, etc).
/// 2. Você roda o script `ferramenta_gerar_licenca/gerar_licenca.dart`
///    (fora do app, na sua máquina) passando esse hash. O script assina o
///    hash com sua CHAVE PRIVADA (que nunca sai da sua máquina, nunca vai
///    pro app) e gera um código de licença em texto.
/// 3. Você manda esse código de volta pro usuário, que cola na tela de
///    licença do app.
/// 4. O app verifica a assinatura usando a CHAVE PÚBLICA embutida em
///    [_chavePublicaBase64] — só isso, nunca precisa de internet nem de
///    contato com você depois da instalação inicial.
///
/// Segurança: como a verificação só usa a chave pública, mesmo alguém que
/// descompile o app não consegue forjar uma licença nova — só quem tem a
/// chave privada (você, offline) consegue assinar hashes válidos.
/// Dados prontos para exibir sobre a licença ativa no dispositivo.
class InfoLicenca {
  final bool vitalicia;
  final int? diasRestantes; // null quando vitalícia
  final DateTime? validoAte; // null quando vitalícia

  InfoLicenca({required this.vitalicia, this.diasRestantes, this.validoAte});
}

class LicencaService {
  // ⚠️ SUBSTITUA pela chave pública real gerada pelo script
  // `ferramenta_gerar_licenca/gerar_chaves.dart` (rode uma vez, guarde a
  // chave privada em local seguro, e cole a chave pública impressa aqui).
  static const String _chavePublicaBase64 =
      'xkFgx-5vO9psl5pBwQPTc87qEbfOlFYfxdLjQkw2Jko=';

  static const List<String> _pacotesCompativeis = [
    'com.example.tracker_editais',
    'com.example.trackereditais',
    'com.trackconcursos.app',
    'com.editaispro.app',
    'com.trackereditais.app',
    'tracker_editais',
    'editaispro',
  ];

  static const String _kLicencaSalva = 'ct_licenca_codigo';
  static const String _kLicencaValidada = 'ct_licenca_validada';
  static const String _kUltimoRelogioLicenca = 'ct_licenca_ultimo_relogio';
  static const String _kIdentificadorWeb = 'ct_licenca_identificador_web';
  static const Duration _toleranciaRetrocessoRelogio = Duration(minutes: 5);

  static final _algoritmo = Ed25519();

  /// Calcula o hash do dispositivo — identifica o aparelho de forma
  /// razoavelmente estável (não muda entre aberturas do app), mas pode
  /// mudar se o app for desinstalado e reinstalado, ou em alguns casos de
  /// atualização de sistema operacional. Isso é uma limitação aceita do
  /// modelo "sem servidor": não há como ter um ID 100% imutável sem
  /// depender de identificadores que as lojas de apps restringem.
  static bool tiposDePacoteCompativeis(String? packageName) {
    if (packageName == null || packageName.trim().isEmpty) return false;

    final pacote = packageName.trim().toLowerCase();
    return _pacotesCompativeis.any((alias) => alias == pacote) ||
        pacote.endsWith('tracker_editais') ||
        pacote.endsWith('editaispro') ||
        pacote.endsWith('trackconcursos');
  }

  static List<String> pacotesCompativeisParaDispositivo(String? packageName) {
    if (packageName == null || packageName.trim().isEmpty) {
      return List<String>.from(_pacotesCompativeis);
    }

    final pacote = packageName.trim().toLowerCase();
    final aliases = <String>{..._pacotesCompativeis, pacote};
    return aliases.toList();
  }

  static Future<List<String>> obterHashesCompativeisDispositivo() async {
    final base = await _obterHashDispositivoBase();
    return [base];
  }

  static Future<String> _obterHashDispositivoBase() async {
    if (kIsWeb) {
      final storage = await AppStorage.getInstance();
      var identificador = storage.getString(_kIdentificadorWeb);
      if (identificador == null || identificador.isEmpty) {
        final aleatorio = Random.secure();
        identificador = List.generate(
          16,
          (_) => aleatorio.nextInt(256).toRadixString(16).padLeft(2, '0'),
        ).join();
        await storage.setString(_kIdentificadorWeb, identificador);
      }
      return sha256
          .convert(utf8.encode('web|$identificador'))
          .toString()
          .toUpperCase()
          .substring(0, 24)
          .replaceAllMapped(RegExp(r'.{4}'), (match) => '${match.group(0)}-')
          .replaceFirst(RegExp(r'-$'), '');
    }

    final deviceInfo = DeviceInfoPlugin();
    final partes = <String>[];

    // O fingerprint do dispositivo deve refletir só o aparelho e não o nome
    // ou package do app. Isso preserva a licença quando o app muda de marca,
    // package ou rótulo visível, sem perder a validação da instalação atual.
    // O parâmetro [packageName] continua aceito para compatibilidade, mas não
    // entra no cálculo para evitar que um rebranding invalide a licença.

    try {
      final android = await deviceInfo.androidInfo;
      partes.addAll([
        android.brand,
        android.model,
        android.device,
        android.board,
        android.id,
        android.fingerprint,
      ]);
    } catch (_) {
      // Não é um erro de verdade: `androidInfo` sempre lança em qualquer
      // plataforma que não seja Android — é assim que detectamos a
      // plataforma aqui. Não logamos porque isso disparia em 100% das
      // aberturas do app em iOS/desktop, poluindo o log sem necessidade.
      try {
        final ios = await deviceInfo.iosInfo;
        partes.addAll([
          ios.identifierForVendor ?? '',
          ios.model,
          ios.systemName,
          ios.utsname.machine,
        ]);
      } catch (_) {
        // Idem acima: plataforma não é iOS nem Android (ex: Linux/Windows
        // no desenvolvimento) — usa só o pacote quando disponível, sem log.
      }
    }

    final bytes = utf8.encode(partes.join('|'));
    final hash = sha256.convert(bytes);
    final hex = hash.toString().toUpperCase().substring(0, 24);
    final blocos = <String>[];
    for (var i = 0; i < hex.length; i += 4) {
      blocos.add(hex.substring(i, i + 4));
    }
    return blocos.join('-');
  }

  static Future<String> obterHashDispositivo() async {
    final packageInfo = await PackageInfo.fromPlatform();
    if (!tiposDePacoteCompativeis(packageInfo.packageName)) {
      return _obterHashDispositivoBase();
    }

    // Compatibilidade entre rebrandings: a mesma instalação deve continuar
    // usando o mesmo fingerprint mesmo se o package/app-name mudar.
    return _obterHashDispositivoBase();
  }

  /// Retorna se o horário atual representa um retrocesso suspeito em relação
  /// ao maior horário observado durante validações anteriores.
  ///
  /// A tolerância evita bloquear pequenos ajustes automáticos do relógio, mas
  /// impede que uma licença expirada seja reativada apenas atrasando o relógio.
  static bool retrocessoDeRelogioDetectado({
    required DateTime agora,
    required DateTime ultimoHorarioObservado,
    Duration tolerancia = _toleranciaRetrocessoRelogio,
  }) => agora.isBefore(ultimoHorarioObservado.subtract(tolerancia));

  /// Retorna se a data de expiração já passou no instante informado.
  static bool licencaExpirada(DateTime validoAte, {DateTime? agora}) =>
      !(agora ?? DateTime.now()).isBefore(validoAte);

  /// Verifica se já existe uma licença válida salva localmente. Sempre
  /// RE-VALIDA a assinatura (não confia cegamente numa flag booleana salva),
  /// pra dificultar que alguém edite o SharedPreferences manualmente para
  /// burlar a checagem.
  static Future<bool> possuiLicencaValida() async {
    final prefs = await AppStorage.getInstance();
    final codigo = prefs.getString(_kLicencaSalva);
    if (codigo == null || codigo.isEmpty) return false;

    final valida = await validarLicenca(codigo, salvarSeValida: false);
    await prefs.setBool(_kLicencaValidada, valida);
    return valida;
  }

  /// Valida um código de licença. Se [salvarSeValida] for true (padrão) e
  /// a licença for válida, ela é salva localmente para as próximas aberturas
  /// do app não precisarem revalidar manualmente.
  static Future<bool> validarLicenca(
    String codigoLicenca, {
    bool salvarSeValida = true,
  }) async {
    try {
      final partes = codigoLicenca.trim().split('.');
      if (partes.length != 2) return false;

      final payloadBytes = base64Url.decode(base64Url.normalize(partes[0]));
      final assinaturaBytes = base64Url.decode(base64Url.normalize(partes[1]));

      final chavePublicaBytes = base64Url.decode(
        base64Url.normalize(_chavePublicaBase64),
      );
      final chavePublica = SimplePublicKey(
        chavePublicaBytes,
        type: KeyPairType.ed25519,
      );

      final assinaturaValida = await _algoritmo.verify(
        payloadBytes,
        signature: Signature(assinaturaBytes, publicKey: chavePublica),
      );
      if (!assinaturaValida) return false;

      final payload =
          jsonDecode(utf8.decode(payloadBytes)) as Map<String, dynamic>;

      // Compatibilidade entre rebrandings: a mesma instalação deve
      // continuar validando mesmo quando o nome do pacote muda.
      final hashesCompativeis = await obterHashesCompativeisDispositivo();
      final hashLicenca = payload['deviceHash'] as String?;
      if (hashLicenca == null || !hashesCompativeis.contains(hashLicenca)) {
        return false;
      }

      // Confere validade, se a licença tiver expiração (licenças
      // vitalícias têm validoAte == null).
      final agora = DateTime.now();
      final ultimoHorario = (await AppStorage.getInstance()).getInt(
        _kUltimoRelogioLicenca,
      );
      if (ultimoHorario != null &&
          retrocessoDeRelogioDetectado(
            agora: agora,
            ultimoHorarioObservado: DateTime.fromMillisecondsSinceEpoch(
              ultimoHorario,
            ),
          )) {
        return false;
      }

      final validoAte = payload['validoAte'] as String?;
      if (validoAte != null) {
        final data = DateTime.tryParse(validoAte);
        if (data == null || licencaExpirada(data, agora: agora)) return false;
      }

      final prefs = await AppStorage.getInstance();
      final ultimoMilissegundo = agora.millisecondsSinceEpoch;
      if (ultimoHorario == null || ultimoMilissegundo > ultimoHorario) {
        await prefs.setInt(_kUltimoRelogioLicenca, ultimoMilissegundo);
      }

      if (salvarSeValida) {
        await prefs.setString(_kLicencaSalva, codigoLicenca.trim());
        await prefs.setBool(_kLicencaValidada, true);
      }

      return true;
    } catch (e) {
      // Código de licença malformado, adulterado, ou assinatura inválida:
      // trata como licença inválida em vez de propagar a exceção — o
      // chamador só precisa saber "válida ou não". Loga a exceção (não o
      // payload) para ajudar a diferenciar bug de tentativa de fraude.
      logErroTratado('LicencaService.validarLicenca', e);
      return false;
    }
  }

  /// Lê a licença salva localmente e devolve dados prontos para exibir
  /// (vitalícia ou dias restantes até expirar). Não revalida a assinatura
  /// aqui — assume que [possuiLicencaValida] já rodou na abertura do app;
  /// isso é só para exibição, não é a checagem de segurança.
  static Future<InfoLicenca?> obterInfoLicenca() async {
    final prefs = await AppStorage.getInstance();
    final codigo = prefs.getString(_kLicencaSalva);
    if (codigo == null || codigo.isEmpty) return null;

    try {
      final partes = codigo.trim().split('.');
      if (partes.length != 2) return null;
      final payloadBytes = base64Url.decode(base64Url.normalize(partes[0]));
      final payload =
          jsonDecode(utf8.decode(payloadBytes)) as Map<String, dynamic>;

      final validoAteStr = payload['validoAte'] as String?;
      if (validoAteStr == null) {
        return InfoLicenca(vitalicia: true);
      }

      final validoAte = DateTime.tryParse(validoAteStr);
      if (validoAte == null) return InfoLicenca(vitalicia: true);

      final hoje = DateTime.now();
      final diasRestantes = validoAte
          .difference(DateTime(hoje.year, hoje.month, hoje.day))
          .inDays;

      return InfoLicenca(
        vitalicia: false,
        diasRestantes: diasRestantes < 0 ? 0 : diasRestantes,
        validoAte: validoAte,
      );
    } catch (e) {
      // Código salvo corrompido: essa função é só para exibição (a
      // validação de segurança já rodou em possuiLicencaValida), então
      // retorna null e a tela trata como "sem info pra mostrar".
      logErroTratado('LicencaService.obterInfoLicenca', e);
      return null;
    }
  }

  /// Remove a licença salva localmente (ex: botão "sair"/"trocar licença"
  /// numa tela de configurações, se você quiser oferecer isso).
  static Future<void> removerLicenca() async {
    final prefs = await AppStorage.getInstance();
    await prefs.remove(_kLicencaSalva);
    await prefs.remove(_kLicencaValidada);
    await prefs.remove(_kUltimoRelogioLicenca);
  }
}

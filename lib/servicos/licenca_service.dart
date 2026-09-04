import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
/// Dados prontos para exibir sobre a licença ativa no dispositivo.
class InfoLicenca {
  final bool vitalicia;
  final int? diasRestantes; // null quando vitalícia
  final DateTime? validoAte; // null quando vitalícia

  InfoLicenca({required this.vitalicia, this.diasRestantes, this.validoAte});
}

class LicencaService {
  static const int _versaoProtocolo = 2;
  static const String _produto = 'tracker_editais';

  // Chaves públicas são deliberadamente distribuídas no aplicativo. As
  // chaves privadas correspondentes devem permanecer fora deste repositório.
  static const Map<String, String> _chavesPublicasBase64 = {
    'primary-2026': 'ZusLWMzDUUHnWTHFUqxD1sUWdVfK5VnhTtM9dIqBca4=',
  };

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
  static const String _kUltimaValidacaoEm = 'ct_licenca_ultima_validacao_em';
  static const Duration _toleranciaRelogio = Duration(minutes: 5);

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
    final deviceInfo = DeviceInfoPlugin();
    final partes = <String>[];

    // O fingerprint do dispositivo deve refletir só o aparelho e não o nome
    // ou package do app. Isso preserva a licença quando o app muda de marca,
    // package ou rótulo visível, sem perder a validação da instalação atual.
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
      try {
        final ios = await deviceInfo.iosInfo;
        partes.addAll([
          ios.identifierForVendor ?? '',
          ios.model,
          ios.systemName,
          ios.utsname.machine,
        ]);
      } catch (_) {
        // Plataforma não suportada / erro ao ler — usa só o pacote quando disponível.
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

  /// Verifica se já existe uma licença válida salva localmente. Sempre
  /// RE-VALIDA a assinatura (não confia cegamente numa flag booleana salva),
  /// pra dificultar que alguém edite o SharedPreferences manualmente para
  /// burlar a checagem.
  static Future<bool> possuiLicencaValida() async {
    final prefs = await SharedPreferences.getInstance();
    final codigo = prefs.getString(_kLicencaSalva);
    if (codigo == null || codigo.isEmpty) return false;

    final valida = await validarLicenca(codigo, salvarSeValida: false);
    await prefs.setBool(_kLicencaValidada, valida);
    return valida;
  }

  /// Valida um código de licença. Se [salvarSeValida] for true (padrão) e
  /// a licença for válida, ela é salva localmente para as próximas aberturas
  /// do app não precisarem revalidar manualmente.
  static Future<bool> validarLicenca(String codigoLicenca, {bool salvarSeValida = true}) async {
    try {
      final partes = codigoLicenca.trim().split('.');
      if (partes.length != 2) return false;

      final payloadBytes = base64Url.decode(base64Url.normalize(partes[0]));
      final assinaturaBytes = base64Url.decode(base64Url.normalize(partes[1]));
      if (assinaturaBytes.length != 64) return false;

      final payload = jsonDecode(utf8.decode(payloadBytes));
      if (payload is! Map<String, dynamic> ||
          payload['version'] != _versaoProtocolo ||
          payload['product'] != _produto) {
        return false;
      }

      final keyId = payload['keyId'];
      if (keyId is! String || keyId.isEmpty) return false;
      final chavePublicaBase64 = _chavesPublicasBase64[keyId];
      if (chavePublicaBase64 == null) return false;

      final chavePublicaBytes = base64Url.decode(base64Url.normalize(chavePublicaBase64));
      if (chavePublicaBytes.length != 32) return false;
      final chavePublica = SimplePublicKey(chavePublicaBytes, type: KeyPairType.ed25519);

      final assinaturaValida = await _algoritmo.verify(
        payloadBytes,
        signature: Signature(assinaturaBytes, publicKey: chavePublica),
      );
      if (!assinaturaValida) return false;

      final hashesCompativeis = await obterHashesCompativeisDispositivo();
      final hashLicenca = payload['deviceHash'] as String?;
      if (hashLicenca == null || !hashesCompativeis.contains(hashLicenca)) return false;

      final validoAte = payload['validoAte'] as String?;
      if (validoAte != null) {
        final data = DateTime.tryParse(validoAte);
        if (data == null || DateTime.now().toUtc().isAfter(data.toUtc())) return false;
      }

      final agora = DateTime.now().toUtc();
      final prefs = await SharedPreferences.getInstance();
      final ultimaValidacaoMs = prefs.getInt(_kUltimaValidacaoEm);
      if (ultimaValidacaoMs != null &&
          agora.isBefore(DateTime.fromMillisecondsSinceEpoch(ultimaValidacaoMs, isUtc: true).subtract(_toleranciaRelogio))) {
        return false;
      }

      if (salvarSeValida) {
        await prefs.setString(_kLicencaSalva, codigoLicenca.trim());
        await prefs.setBool(_kLicencaValidada, true);
      }
      await prefs.setInt(_kUltimaValidacaoEm, agora.millisecondsSinceEpoch);

      return true;
    } catch (_) {
      return false;
    }
  }

  /// Lê a licença salva localmente e devolve dados prontos para exibir
  /// (vitalícia ou dias restantes até expirar). Não revalida a assinatura
  /// aqui — assume que [possuiLicencaValida] já rodou na abertura do app;
  /// isso é só para exibição, não é a checagem de segurança.
  static Future<InfoLicenca?> obterInfoLicenca() async {
    final prefs = await SharedPreferences.getInstance();
    final codigo = prefs.getString(_kLicencaSalva);
    if (codigo == null || codigo.isEmpty) return null;

    try {
      final partes = codigo.trim().split('.');
      if (partes.length != 2) return null;
      final payloadBytes = base64Url.decode(base64Url.normalize(partes[0]));
      final payload = jsonDecode(utf8.decode(payloadBytes)) as Map<String, dynamic>;

      final validoAteStr = payload['validoAte'] as String?;
      if (validoAteStr == null) {
        return InfoLicenca(vitalicia: true);
      }

      final validoAte = DateTime.tryParse(validoAteStr);
      if (validoAte == null) return InfoLicenca(vitalicia: true);

      final hoje = DateTime.now();
      final diasRestantes = validoAte.difference(DateTime(hoje.year, hoje.month, hoje.day)).inDays;

      return InfoLicenca(vitalicia: false, diasRestantes: diasRestantes < 0 ? 0 : diasRestantes, validoAte: validoAte);
    } catch (_) {
      return null;
    }
  }

  /// Remove a licença salva localmente (ex: botão "sair"/"trocar licença"
  /// numa tela de configurações, se você quiser oferecer isso).
  static Future<void> removerLicenca() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kLicencaSalva);
    await prefs.remove(_kLicencaValidada);
    await prefs.remove(_kUltimaValidacaoEm);
  }
}
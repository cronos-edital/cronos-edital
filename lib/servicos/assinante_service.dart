import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../log_utils.dart';

/// Desfecho de uma tentativa de entrada do assinante.
///
/// O login tratava três situações como uma só, e a interface acusava a senha
/// em todas: assinatura já emitida, aparelho novo aguardando o administrador e
/// aparelho que pertence a outra conta. Só a primeira delas é problema de
/// credencial, então o desfecho precisa ser distinguido.
class ResultadoEntradaAssinante {
  const ResultadoEntradaAssinante({
    required this.ativa,
    this.credenciaisRecusadas = false,
    this.dispositivoRegistrado = false,
    this.aguardandoLiberacao = false,
    this.dispositivoDeOutroUsuario = false,
  });

  /// `true` quando a licença foi ativada neste aparelho.
  final bool ativa;

  /// O painel recusou e-mail ou senha.
  final bool credenciaisRecusadas;

  /// O aparelho foi vinculado à conta agora, ou já estava vinculado.
  final bool dispositivoRegistrado;

  /// O aparelho está registrado, mas ainda sem licença emitida.
  final bool aguardandoLiberacao;

  /// O código do aparelho já pertence a outra conta.
  final bool dispositivoDeOutroUsuario;
}

/// Desfecho do POST que vincula o aparelho à conta.
class StatusRegistroAparelho {
  const StatusRegistroAparelho._({
    required this.registrado,
    required this.novo,
    required this.deOutroUsuario,
  });

  /// 201 criou o vínculo; 200 confirmou um vínculo que já era do próprio usuário.
  const StatusRegistroAparelho.registrado(bool novo)
    : this._(registrado: true, novo: novo, deOutroUsuario: false);

  const StatusRegistroAparelho.recusado()
    : this._(registrado: false, novo: false, deOutroUsuario: false);

  const StatusRegistroAparelho.deOutroUsuario()
    : this._(registrado: false, novo: false, deOutroUsuario: true);

  final bool registrado;
  final bool novo;
  final bool deOutroUsuario;
}

/// Cliente da área do assinante no painel do Cronos Edital.
///
/// O login troca e-mail e senha por uma sessão do painel. Essa sessão devolve
/// a licença Ed25519 do dispositivo, que o aplicativo verifica localmente. A
/// assinatura continua sendo a única autoridade de Premium: o painel não
/// concede acesso por si, ele entrega o token.
class AssinanteService {
  AssinanteService({required this.baseUrl, http.Client? cliente})
    : _cliente = cliente ?? http.Client();

  final String baseUrl;
  final http.Client _cliente;

  String get rotaLogin => '$baseUrl/api/login';
  String get rotaLicenca => '$baseUrl/api/minha-licenca';

  /// Autentica e devolve a licença emitida para o dispositivo.
  ///
  /// Devolve `null` quando o painel recusa as credenciais ou ainda não liberou
  /// o dispositivo.
  Future<String?> entrar({
    required String email,
    required String senha,
    String? cookieSessao,
  }) async {
    final resposta = await _cliente
        .post(
          Uri.parse(rotaLogin),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({'email': email.trim(), 'senha': senha}),
        )
        .timeout(const Duration(seconds: 15));
    if (resposta.statusCode != 200) {
      return null;
    }
    final sessao = cookieSessao ?? _cookieDaResposta(resposta);
    if (sessao == null || sessao.isEmpty) return null;

    final licenca = await _cliente
        .get(Uri.parse(rotaLicenca), headers: {'Cookie': 'sessao=$sessao'})
        .timeout(const Duration(seconds: 15));
    if (licenca.statusCode != 200) return null;
    final dados = _decodificar(licenca.body);
    if (dados == null) return null;
    final codigo = (dados['codigo'] ?? '').toString().trim();
    return codigo.isEmpty ? null : codigo;
  }

  /// Libera a área do assinante quando o painel confirma assinatura Premium.
  ///
  /// `autorizar` recebe a licença e decide, verificando a assinatura Ed25519
  /// contra o código do dispositivo desta instalação.
  Future<ResultadoEntradaAssinante> entrarEOuvenir({
    required String email,
    required String senha,
    required String deviceCode,
    required Future<bool> Function(String token) autorizar,
  }) async {
    try {
      final sessao = await _abrirSessao(email: email, senha: senha);
      if (sessao == null) {
        return const ResultadoEntradaAssinante(
          ativa: false,
          credenciaisRecusadas: true,
        );
      }

      var codigo = await _codigoDaLicenca(sessao);
      var registro = const StatusRegistroAparelho.recusado();

      if (codigo == null || codigo.isEmpty) {
        // Primeiro login deste aparelho. Sem este passo a conta ficava sem
        // dispositivo vinculado, o administrador não tinha o que liberar e o
        // usuário era obrigado a colar o código no navegador.
        registro = await _registrarAparelho(sessao, deviceCode);
        if (registro.deOutroUsuario) {
          return const ResultadoEntradaAssinante(
            ativa: false,
            dispositivoDeOutroUsuario: true,
          );
        }
        if (registro.registrado) codigo = await _codigoDaLicenca(sessao);
      }

      if (codigo == null || codigo.isEmpty) {
        return ResultadoEntradaAssinante(
          ativa: false,
          dispositivoRegistrado: registro.registrado,
          aguardandoLiberacao: registro.registrado,
        );
      }

      return ResultadoEntradaAssinante(ativa: await autorizar(codigo));
    } on Object catch (erro) {
      logErroTratado('AssinanteService.entrarEOuvenir', erro);
      return const ResultadoEntradaAssinante(ativa: false);
    }
  }

  Future<String?> _abrirSessao({
    required String email,
    required String senha,
    String? cookie,
  }) async {
    final resposta = await _cliente
        .post(
          Uri.parse(rotaLogin),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({'email': email.trim(), 'senha': senha}),
        )
        .timeout(const Duration(seconds: 15));
    if (resposta.statusCode != 200) return null;
    final sessao = cookie ?? _cookieDaResposta(resposta);
    if (sessao == null || sessao.isEmpty) return null;
    return sessao;
  }

  Future<String?> _codigoDaLicenca(String sessao) async {
    final licenca = await _cliente
        .get(Uri.parse(rotaLicenca), headers: {'Cookie': 'sessao=$sessao'})
        .timeout(const Duration(seconds: 15));
    if (licenca.statusCode != 200) return null;
    final dados = _decodificar(licenca.body);
    if (dados == null) return null;
    return (dados['codigo'] ?? '').toString().trim();
  }

  /// Registra o aparelho e distingue "já era meu" de "é de outra conta".
  ///
  /// Um 409 aqui nunca significa erro do usuário: significa que este aparelho
  /// já está sob outra assinatura, e a interface precisa dizer isso em vez de
  /// sugerir senha errada.
  Future<StatusRegistroAparelho> _registrarAparelho(
    String sessao,
    String deviceCode,
  ) async {
    final resposta = await _cliente
        .post(
          Uri.parse(rotaLicenca),
          headers: <String, String>{
            'Content-Type': 'application/json',
            'Cookie': 'sessao=$sessao',
          },
          body: jsonEncode(<String, String>{'deviceCode': deviceCode}),
        )
        .timeout(const Duration(seconds: 15));
    if (resposta.statusCode == 409) {
      return const StatusRegistroAparelho.deOutroUsuario();
    }
    if (resposta.statusCode == 200 || resposta.statusCode == 201) {
      return StatusRegistroAparelho.registrado(resposta.statusCode == 201);
    }
    return const StatusRegistroAparelho.recusado();
  }

  Map<String, dynamic>? _decodificar(String corpo) {
    try {
      final valor = jsonDecode(corpo);
      return valor is Map<String, dynamic> ? valor : null;
    } on FormatException {
      return null;
    }
  }

  String? _cookieDaResposta(http.Response resposta) {
    final unico = resposta.headers[HttpHeaders.setCookieHeader];
    final cabecalhos = unico == null
        ? const <String>[]
        : (unico.split(',').map((parte) => parte.trim()).toList());
    for (final cabecalho in cabecalhos) {
      final par = cabecalho.split(';').first.trim();
      final separador = par.indexOf('=');
      if (separador <= 0) continue;
      if (par.substring(0, separador).trim() != 'sessao') continue;
      final valor = par.substring(separador + 1).trim();
      return valor.isEmpty ? null : valor;
    }
    return null;
  }

  void dispose() => _cliente.close();
}

/// Constrói o cliente validando a base.
///
/// Exige HTTPS e forbids caminho, para que o cookie de sessão nunca seja
/// enviado para um host inesperado.
AssinanteService assinanteServicePara({required String baseUrl}) {
  final valor = baseUrl.trim();
  final uri = Uri.tryParse(valor);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.path.trim().isNotEmpty ||
      uri.hasQuery ||
      uri.userInfo.isNotEmpty ||
      valor != kPainelAssinanteUrl) {
    throw ArgumentError('baseUrl deve ser a raiz HTTPS do painel.');
  }
  return AssinanteService(baseUrl: valor);
}

/// Base do painel usada pelo aplicativo.
const String kPainelAssinanteUrl = 'https://cronoseditais.vercel.app';

AssinanteService criarAssinanteService() =>
    assinanteServicePara(baseUrl: kPainelAssinanteUrl);

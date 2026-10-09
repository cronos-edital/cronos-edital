import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../log_utils.dart';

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
  Future<bool> entrarEOuvenir({
    required String email,
    required String senha,
    required Future<bool> Function(String token) autorizar,
  }) async {
    try {
      final licenca = await entrar(email: email, senha: senha);
      if (licenca == null) return false;
      return await autorizar(licenca);
    } on Object catch (erro) {
      logErroTratado('AssinanteService.entrarEOuvenir', erro);
      return false;
    }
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

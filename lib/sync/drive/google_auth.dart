import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'loopback_receiver.dart';

class GoogleAuthErro implements Exception {
  const GoogleAuthErro(this.mensagem, {this.precisaReconectar = false});
  final String mensagem;
  final bool precisaReconectar;
  @override
  String toString() => mensagem;
}

/// Onde o refresh token fica guardado (o app usa `app_settings`, fora do
/// backup do Android: `allowBackup=false`).
abstract class TokenStore {
  Future<String?> lerRefreshToken();
  Future<void> salvarRefreshToken(String token);
  Future<void> apagar();
}

class GoogleOAuthConfig {
  const GoogleOAuthConfig({required this.clientId, required this.clientSecret});

  /// IDs de cliente "App para computador" não são segredo (política do Google
  /// para apps instalados) e vão no binário via --dart-define.
  static const doAmbiente = GoogleOAuthConfig(
    clientId: String.fromEnvironment('GOOGLE_CLIENT_ID'),
    clientSecret: String.fromEnvironment('GOOGLE_CLIENT_SECRET'),
  );

  final String clientId;
  final String clientSecret;
  bool get configurado => clientId.isNotEmpty;
}

/// OAuth 2.0 para apps instalados: PKCE (S256) + redirecionamento em
/// 127.0.0.1. Escopo único: `drive.appdata`.
class GoogleAuth {
  GoogleAuth({
    required this.config,
    required this.store,
    required this.abrirNavegador,
    http.Client? cliente,
    Future<LoopbackReceiver> Function()? receptor,
    DateTime Function()? agora,
    Random? aleatorio,
    this.esperaEntreTentativas = const Duration(seconds: 3),
    this.tentativasDeRede = 20,
  }) : _http = cliente ?? http.Client(),
       _receptor = receptor ?? iniciarLoopbackReceiver,
       _agora = agora ?? DateTime.now,
       _random = aleatorio ?? Random.secure();

  static const escopo = 'https://www.googleapis.com/auth/drive.appdata';
  static const _autorizar = 'https://accounts.google.com/o/oauth2/v2/auth';
  static const _tokenUrl = 'https://oauth2.googleapis.com/token';
  static const _revogar = 'https://oauth2.googleapis.com/revoke';

  final GoogleOAuthConfig config;
  final TokenStore store;
  final Future<bool> Function(Uri url) abrirNavegador;
  final http.Client _http;
  final Future<LoopbackReceiver> Function() _receptor;
  final DateTime Function() _agora;
  final Random _random;

  /// No Android, enquanto o navegador está na frente o app fica em segundo
  /// plano e o sistema pode bloquear a rede dele. Por isso a chamada de rede
  /// do login é repetida até o app voltar ao primeiro plano.
  final Duration esperaEntreTentativas;
  final int tentativasDeRede;

  String? _acesso;
  DateTime _expira = DateTime.fromMillisecondsSinceEpoch(0);

  Future<bool> get conectado async => (await store.lerRefreshToken()) != null;

  String _aleatorio(int bytes) => base64Url
      .encode(List.generate(bytes, (_) => _random.nextInt(256)))
      .replaceAll('=', '');

  static String desafioPkce(String verificador) => base64Url
      .encode(sha256.convert(ascii.encode(verificador)).bytes)
      .replaceAll('=', '');

  /// Abre o navegador, espera o retorno e guarda o refresh token.
  Future<void> conectar({Duration limite = const Duration(minutes: 3)}) async {
    if (!config.configurado) {
      throw const GoogleAuthErro('Login Google não configurado neste build.');
    }
    final receptor = await _receptor();
    try {
      final verificador = _aleatorio(48);
      final estado = _aleatorio(24);
      final redirect = 'http://127.0.0.1:${receptor.porta}/oauth2callback';
      final url = Uri.parse(_autorizar).replace(
        queryParameters: {
          'client_id': config.clientId,
          'redirect_uri': redirect,
          'response_type': 'code',
          'scope': escopo,
          'code_challenge': desafioPkce(verificador),
          'code_challenge_method': 'S256',
          'state': estado,
          'access_type': 'offline',
          'prompt': 'consent',
        },
      );
      if (!await abrirNavegador(url)) {
        throw const GoogleAuthErro('Não foi possível abrir o navegador.');
      }
      final Map<String, String> retorno;
      try {
        retorno = await receptor.aguardar(limite);
      } on Exception {
        throw const GoogleAuthErro('Tempo esgotado esperando o login.');
      }
      if (retorno['state'] != estado) {
        throw const GoogleAuthErro('Resposta de login inválida.');
      }
      if (retorno['error'] != null) {
        throw GoogleAuthErro(
          retorno['error'] == 'access_denied'
              ? 'Acesso não autorizado.'
              : 'Erro no login: ${retorno['error']}',
        );
      }
      final codigo = retorno['code'];
      if (codigo == null || codigo.isEmpty) {
        throw const GoogleAuthErro('Resposta de login sem código.');
      }
      final json = await _token({
        'grant_type': 'authorization_code',
        'code': codigo,
        'code_verifier': verificador,
        'redirect_uri': redirect,
      }, tentativas: tentativasDeRede);
      final refresh = json['refresh_token'] as String?;
      if (refresh == null) {
        throw const GoogleAuthErro('O Google não devolveu permissão offline.');
      }
      await store.salvarRefreshToken(refresh);
      _guardarAcesso(json);
    } finally {
      await receptor.fechar();
    }
  }

  void _guardarAcesso(Map json) {
    _acesso = json['access_token'] as String?;
    final seg = (json['expires_in'] as num?)?.toInt() ?? 0;
    _expira = _agora().add(Duration(seconds: seg - 60));
  }

  Future<Map> _token(Map<String, String> campos, {int? tentativas}) async {
    http.Response? r;
    Object? ultimoErro;
    final limite = tentativas ?? 1;
    for (var i = 0; i < limite && r == null; i++) {
      if (i > 0) await Future<void>.delayed(esperaEntreTentativas);
      try {
        r = await _http
            .post(
              Uri.parse(_tokenUrl),
              body: {
                'client_id': config.clientId,
                if (config.clientSecret.isNotEmpty)
                  'client_secret': config.clientSecret,
                ...campos,
              },
            )
            .timeout(const Duration(seconds: 20));
      } catch (e) {
        ultimoErro = e;
      }
    }
    if (r == null) {
      throw GoogleAuthErro(
        'Sem conexão com o Google (${ultimoErro.runtimeType}). '
        'Verifique a internet e tente de novo.',
      );
    }
    final dynamic json = jsonDecode(utf8.decode(r.bodyBytes));
    if (r.statusCode != 200) {
      final erro = json is Map ? json['error']?.toString() : null;
      throw GoogleAuthErro(
        erro == 'invalid_grant'
            ? 'A conexão com o Google expirou. Conecte de novo.'
            : 'Falha ao autenticar ($erro).',
        precisaReconectar: erro == 'invalid_grant',
      );
    }
    return json as Map;
  }

  /// Access token válido; renova com o refresh token quando necessário.
  Future<String> tokenDeAcesso() async {
    if (_acesso != null && _agora().isBefore(_expira)) return _acesso!;
    final refresh = await store.lerRefreshToken();
    if (refresh == null) {
      throw const GoogleAuthErro(
        'Conta Google não conectada.',
        precisaReconectar: true,
      );
    }
    try {
      final json = await _token({
        'grant_type': 'refresh_token',
        'refresh_token': refresh,
      });
      _guardarAcesso(json);
      return _acesso!;
    } on GoogleAuthErro catch (e) {
      if (e.precisaReconectar) await store.apagar();
      rethrow;
    }
  }

  /// Desconecta e revoga a permissão no Google (se possível).
  Future<void> desconectar() async {
    final refresh = await store.lerRefreshToken();
    _acesso = null;
    await store.apagar();
    if (refresh == null) return;
    try {
      await _http
          .post(Uri.parse(_revogar), body: {'token': refresh})
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      // Sem rede: o token local já foi apagado; a revogação é só garantia.
    }
  }
}

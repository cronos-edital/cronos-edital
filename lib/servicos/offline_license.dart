import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'assinante_service.dart';
import 'premium_gate.dart';

const Set<String> _premiumProductIds = <String>{
  'premium_monthly',
  'premium_yearly',
};

/// Resposta da licenciadora sobre uma licença já ativada neste aparelho.
enum StatusLicencaRemota {
  ativa,
  substituida,
  revogada,
  expirada,
  desconhecida,
}

Future<Map<String, dynamic>?> _postarStatus(
  String token,
  http.Client? cliente,
) async {
  final http_ = cliente ?? http.Client();
  try {
    final resposta = await http_
        .post(
          Uri.parse('$kPainelAssinanteUrl/api/licenca/status'),
          headers: const <String, String>{'Content-Type': 'application/json'},
          body: jsonEncode(<String, String>{'token': token}),
        )
        .timeout(const Duration(seconds: 10));
    if (resposta.statusCode != 200) return null;
    final dados = jsonDecode(resposta.body);
    return dados is Map<String, dynamic> ? dados : null;
  } on Exception {
    return null;
  } finally {
    if (cliente == null) http_.close();
  }
}

/// Pergunta à licenciadora o estado de [token]. Devolve `null` quando não há
/// resposta confiável (rede, servidor ou formato), caso em que nada muda.
Future<StatusLicencaRemota?> consultarStatusLicenca(
  String token, {
  http.Client? cliente,
}) async {
  return switch ((await _postarStatus(token, cliente))?['status']) {
    'ativa' => StatusLicencaRemota.ativa,
    'substituida' => StatusLicencaRemota.substituida,
    'revogada' => StatusLicencaRemota.revogada,
    'expirada' => StatusLicencaRemota.expirada,
    'desconhecida' => StatusLicencaRemota.desconhecida,
    _ => null,
  };
}

/// Código que substituiu [token] após uma renovação, ou `null`.
Future<String?> buscarLicencaSubstituta(
  String token, {
  http.Client? cliente,
}) async {
  final codigo = (await _postarStatus(token, cliente))?['codigo'];
  return codigo is String && codigo.isNotEmpty ? codigo : null;
}

class OfflineLicense {
  const OfflineLicense({
    required this.deviceCode,
    required this.expiresAt,
    required this.products,
  });

  final String deviceCode;
  final DateTime expiresAt;
  final Set<String> products;

  bool get grantsPremium => products.isNotEmpty;
}

class OfflineLicenseVerifier {
  OfflineLicenseVerifier({required this.publicKey, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final SimplePublicKey publicKey;
  final DateTime Function() _clock;
  final Ed25519 _algorithm = Ed25519();

  Future<OfflineLicense?> verify({
    required String token,
    required String deviceCode,
  }) async {
    final parts = token.trim().split('.');
    if (parts.length != 2 || parts.any((part) => part.isEmpty)) return null;

    try {
      final payload = base64Url.decode(base64Url.normalize(parts[0]));
      final bytes = base64Url.decode(base64Url.normalize(parts[1]));
      // Outro tamanho faz o verificador lançar erro em vez de recusar.
      if (bytes.length != 64) return null;
      final signature = Signature(bytes, publicKey: publicKey);
      if (!await _algorithm.verify(payload, signature: signature)) return null;

      final data = jsonDecode(utf8.decode(payload));
      if (data is! Map<String, dynamic> || data['deviceCode'] != deviceCode) {
        return null;
      }
      final expiresAt = DateTime.tryParse(
        data['expiresAt'] as String? ?? '',
      )?.toUtc();
      final products = (data['products'] as List<dynamic>?)
          ?.whereType<String>()
          .where((product) => product.isNotEmpty)
          .toSet();
      if (expiresAt == null || products == null || products.isEmpty) {
        return null;
      }
      if (!products.every(_premiumProductIds.contains)) return null;
      if (!_clock().toUtc().isBefore(expiresAt)) {
        return null;
      }

      return OfflineLicense(
        deviceCode: deviceCode,
        expiresAt: expiresAt,
        products: Set<String>.unmodifiable(products),
      );
    } on FormatException {
      return null;
    }
  }
}

class OfflineLicenseService {
  OfflineLicenseService({
    OfflineLicenseVerifier? verifier,
    Random? random,
    DateTime Function()? clock,
    Future<StatusLicencaRemota?> Function(String token)? consultarStatus,
    Future<String?> Function(String token)? buscarSubstituta,
  }) : _verifier = verifier ?? _productionVerifier(),
       _random = random ?? Random.secure(),
       _clock = clock ?? DateTime.now,
       _consultarStatus = consultarStatus ?? consultarStatusLicenca,
       _buscarSubstituta = buscarSubstituta ?? buscarLicencaSubstituta;

  static final OfflineLicenseService instance = OfflineLicenseService();

  static const String publicKeyBase64 =
      'vll3LLtqqKYvVy0rc1N9ib0j5T4LvunkIi-mooOH0XU=';
  static const String _deviceCodeKey = 'ct_offline_license_device_code';
  static const String _licenseTokenKey = 'ct_offline_license_token';
  static const String _ultimaConfirmacaoKey =
      'ct_offline_license_last_online_ok';
  static const String _ultimaConsultaKey =
      'ct_offline_license_last_online_attempt';
  static const Duration _intervaloConsulta = Duration(hours: 24);
  static const Duration _toleranciaSemConfirmacao = Duration(days: 30);

  final OfflineLicenseVerifier _verifier;
  final Random _random;
  final DateTime Function() _clock;
  final Future<StatusLicencaRemota?> Function(String token) _consultarStatus;
  final Future<String?> Function(String token) _buscarSubstituta;

  DateTime get _agora => _clock().toUtc();

  DateTime? _lerData(SharedPreferences preferences, String chave) {
    return DateTime.tryParse(preferences.getString(chave) ?? '')?.toUtc();
  }

  Future<void> _registrarConfirmacao(SharedPreferences preferences) {
    return preferences.setString(
      _ultimaConfirmacaoKey,
      _agora.toIso8601String(),
    );
  }

  /// Sem registro não há suspensão: licenças ativadas antes desta verificação
  /// existir recebem o prazo inteiro em [initialize].
  bool _suspensa(SharedPreferences preferences) {
    final ultima = _lerData(preferences, _ultimaConfirmacaoKey);
    return ultima != null &&
        _agora.difference(ultima) > _toleranciaSemConfirmacao;
  }

  static OfflineLicenseVerifier _productionVerifier() {
    return OfflineLicenseVerifier(
      publicKey: SimplePublicKey(
        base64Url.decode(base64Url.normalize(publicKeyBase64)),
        type: KeyPairType.ed25519,
      ),
    );
  }

  Future<String> deviceCode() async {
    final preferences = await SharedPreferences.getInstance();
    final existing = preferences.getString(_deviceCodeKey);
    if (existing != null && existing.isNotEmpty) return existing;

    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    final code = base64UrlEncode(bytes).replaceAll('=', '').toUpperCase();
    await preferences.setString(_deviceCodeKey, code);
    return code;
  }

  Future<bool> activate(String token) async {
    final code = await deviceCode();
    final license = await _verifier.verify(token: token, deviceCode: code);
    if (license == null || !license.grantsPremium) return false;

    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_licenseTokenKey, token.trim());
    await _registrarConfirmacao(preferences);
    await PremiumGate.instance.setPremium(true);
    return true;
  }

  Future<bool> initialize() async {
    final preferences = await SharedPreferences.getInstance();
    final token = preferences.getString(_licenseTokenKey);
    if (token == null || token.isEmpty) {
      await PremiumGate.instance.setPremium(false);
      return false;
    }

    final license = await _verifier.verify(
      token: token,
      deviceCode: await deviceCode(),
    );
    final active = license?.grantsPremium ?? false;
    if (!active) {
      await PremiumGate.instance.setPremium(false);
      await preferences.remove(_licenseTokenKey);
      return false;
    }
    if (_lerData(preferences, _ultimaConfirmacaoKey) == null) {
      await _registrarConfirmacao(preferences);
    }
    final liberada = !_suspensa(preferences);
    await PremiumGate.instance.setPremium(liberada);
    return liberada;
  }

  /// Confere na licenciadora se a licença ainda vale, no máximo uma vez a
  /// cada 24 horas. Só uma resposta explícita de revogada ou expirada remove
  /// a licença; sem resposta, nada muda além do prazo de tolerância.
  Future<void> revalidarOnline() async {
    final preferences = await SharedPreferences.getInstance();
    final token = preferences.getString(_licenseTokenKey);
    if (token == null || token.isEmpty) return;
    final license = await _verifier.verify(
      token: token,
      deviceCode: await deviceCode(),
    );
    if (license == null) return;

    final ultimaConsulta = _lerData(preferences, _ultimaConsultaKey);
    if (ultimaConsulta != null &&
        _agora.difference(ultimaConsulta) < _intervaloConsulta) {
      return;
    }
    await preferences.setString(_ultimaConsultaKey, _agora.toIso8601String());

    final StatusLicencaRemota? status;
    try {
      status = await _consultarStatus(token);
    } on Exception {
      return;
    }
    switch (status) {
      case null:
        return;
      case StatusLicencaRemota.substituida:
        // Só troca por um código válido para este aparelho; sem ele, mantém a
        // licença atual e tenta de novo na próxima consulta.
        final novo = await _buscarSubstituta(token);
        if (novo != null) await activate(novo);
      case StatusLicencaRemota.ativa:
      case StatusLicencaRemota.desconhecida:
        await _registrarConfirmacao(preferences);
        await PremiumGate.instance.setPremium(true);
      case StatusLicencaRemota.revogada:
      case StatusLicencaRemota.expirada:
        await preferences.remove(_licenseTokenKey);
        await preferences.remove(_ultimaConfirmacaoKey);
        await PremiumGate.instance.setPremium(false);
    }
  }

  /// Devolve o token persistido somente depois de confirmar a assinatura,
  /// expiração e vínculo com este dispositivo. A interface nunca o recebe.
  Future<String?> activeToken() async {
    final preferences = await SharedPreferences.getInstance();
    final token = preferences.getString(_licenseTokenKey);
    if (token == null || token.isEmpty) return null;
    final license = await _verifier.verify(
      token: token,
      deviceCode: await deviceCode(),
    );
    if (license?.grantsPremium != true || _suspensa(preferences)) return null;
    return token;
  }
}

import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'premium_gate.dart';

const Set<String> _premiumProductIds = <String>{
  'premium_monthly',
  'premium_yearly',
};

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
      final signature = Signature(
        base64Url.decode(base64Url.normalize(parts[1])),
        publicKey: publicKey,
      );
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
  OfflineLicenseService({OfflineLicenseVerifier? verifier, Random? random})
    : _verifier = verifier ?? _productionVerifier(),
      _random = random ?? Random.secure();

  static final OfflineLicenseService instance = OfflineLicenseService();

  static const String publicKeyBase64 =
      'vll3LLtqqKYvVy0rc1N9ib0j5T4LvunkIi-mooOH0XU=';
  static const String _deviceCodeKey = 'ct_offline_license_device_code';
  static const String _licenseTokenKey = 'ct_offline_license_token';

  final OfflineLicenseVerifier _verifier;
  final Random _random;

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
    await PremiumGate.instance.setPremium(active);
    if (!active) await preferences.remove(_licenseTokenKey);
    return active;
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
    return license?.grantsPremium == true ? token : null;
  }
}

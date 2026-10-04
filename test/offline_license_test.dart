import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker_editais/servicos/offline_license.dart';
import 'package:tracker_editais/servicos/premium_gate.dart';

void main() {
  final algorithm = Ed25519();

  Future<String> signedLicense({
    required SimpleKeyPair keyPair,
    required String deviceCode,
    required DateTime expiresAt,
    List<String> products = const <String>['premium_monthly'],
  }) async {
    final payload = utf8.encode(
      jsonEncode(<String, Object>{
        'deviceCode': deviceCode,
        'expiresAt': expiresAt.toUtc().toIso8601String(),
        'products': products,
      }),
    );
    final signature = await algorithm.sign(payload, keyPair: keyPair);

    return '${base64UrlEncode(payload).replaceAll('=', '')}.'
        '${base64UrlEncode(signature.bytes).replaceAll('=', '')}';
  }

  test('aceita licença assinada vinculada ao código do dispositivo', () async {
    final keyPair = await algorithm.newKeyPair();
    final publicKey = await keyPair.extractPublicKey();
    final token = await signedLicense(
      keyPair: keyPair,
      deviceCode: 'CRONOS-DEVICE-1',
      expiresAt: DateTime.utc(2030),
    );
    final verifier = OfflineLicenseVerifier(
      publicKey: publicKey,
      clock: () => DateTime.utc(2029),
    );

    final license = await verifier.verify(
      token: token,
      deviceCode: 'CRONOS-DEVICE-1',
    );

    expect(license, isNotNull);
    expect(license!.products, contains('premium_monthly'));
  });

  test('rejeita licença assinada sem produto Premium permitido', () async {
    final keyPair = await algorithm.newKeyPair();
    final publicKey = await keyPair.extractPublicKey();
    final token = await signedLicense(
      keyPair: keyPair,
      deviceCode: 'DEVICE-1',
      expiresAt: DateTime.utc(2030),
      products: <String>['unknown_product'],
    );
    final verifier = OfflineLicenseVerifier(
      publicKey: publicKey,
      clock: () => DateTime.utc(2029),
    );

    expect(await verifier.verify(token: token, deviceCode: 'DEVICE-1'), isNull);
  });

  test('mantém código de ativação estável por instalação', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final service = OfflineLicenseService();

    final firstCode = await service.deviceCode();
    final secondCode = await service.deviceCode();

    expect(firstCode, matches(RegExp(r'^[A-Z0-9_-]{22}$')));
    expect(firstCode, isNot(startsWith('CRONOS-')));
    expect(secondCode, firstCode);
  });

  test('mantém licença de código legado ativa após migração', () async {
    const legacyCode = 'CRONOS-DEVICE-1';
    SharedPreferences.setMockInitialValues(<String, Object>{
      'ct_offline_license_device_code': legacyCode,
    });
    final keyPair = await algorithm.newKeyPair();
    final publicKey = await keyPair.extractPublicKey();
    final service = OfflineLicenseService(
      verifier: OfflineLicenseVerifier(
        publicKey: publicKey,
        clock: () => DateTime.utc(2029),
      ),
    );
    final token = await signedLicense(
      keyPair: keyPair,
      deviceCode: legacyCode,
      expiresAt: DateTime.utc(2030),
    );

    expect(await service.deviceCode(), legacyCode);
    expect(await service.activate(token), isTrue);
  });

  test('ativa Premium somente com licença válida do dispositivo', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final keyPair = await algorithm.newKeyPair();
    final publicKey = await keyPair.extractPublicKey();
    final service = OfflineLicenseService(
      verifier: OfflineLicenseVerifier(
        publicKey: publicKey,
        clock: () => DateTime.utc(2029),
      ),
    );
    final deviceCode = await service.deviceCode();
    final token = await signedLicense(
      keyPair: keyPair,
      deviceCode: deviceCode,
      expiresAt: DateTime.utc(2030),
    );

    expect(await service.activate(token), isTrue);
    expect(await service.activeToken(), token);
  });

  test('restaura licença válida ao iniciar o aplicativo', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final keyPair = await algorithm.newKeyPair();
    final publicKey = await keyPair.extractPublicKey();
    final verifier = OfflineLicenseVerifier(
      publicKey: publicKey,
      clock: () => DateTime.utc(2029),
    );
    final service = OfflineLicenseService(verifier: verifier);
    final token = await signedLicense(
      keyPair: keyPair,
      deviceCode: await service.deviceCode(),
      expiresAt: DateTime.utc(2030),
    );
    await service.activate(token);
    PremiumGate.instance.resetForTests();

    expect(
      await OfflineLicenseService(verifier: verifier).initialize(),
      isTrue,
    );
  });
}

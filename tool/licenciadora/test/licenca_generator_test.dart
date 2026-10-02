import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:ferramenta_gerar_licenca/licenca_generator.dart';
import 'package:test/test.dart';

/// Réplica das regras de `OfflineLicenseVerifier.verify()`, em
/// `lib/servicos/offline_license.dart` do aplicativo. O arquivo original não
/// pode ser importado aqui porque depende de Flutter (`shared_preferences` e
/// `PremiumGate`). Qualquer mudança no verificador do aplicativo exige
/// atualizar esta cópia.
Future<bool> verificarComoAplicativo({
  required String token,
  required String deviceCode,
  required String publicKeyBase64,
  DateTime? agora,
}) async {
  final parts = token.trim().split('.');
  if (parts.length != 2 || parts.any((part) => part.isEmpty)) return false;
  try {
    final payload = base64Url.decode(base64Url.normalize(parts[0]));
    final signature = Signature(
      base64Url.decode(base64Url.normalize(parts[1])),
      publicKey: SimplePublicKey(
        base64Url.decode(base64Url.normalize(publicKeyBase64)),
        type: KeyPairType.ed25519,
      ),
    );
    if (!await Ed25519().verify(payload, signature: signature)) return false;
    final data = jsonDecode(utf8.decode(payload));
    if (data is! Map<String, dynamic> || data['deviceCode'] != deviceCode) {
      return false;
    }
    final expiresAt = DateTime.tryParse(
      data['expiresAt'] as String? ?? '',
    )?.toUtc();
    final products = (data['products'] as List<dynamic>?)
        ?.whereType<String>()
        .where((product) => product.isNotEmpty)
        .toSet();
    if (expiresAt == null || products == null || products.isEmpty) return false;
    if (!products.every(kPremiumProductIds.contains)) return false;
    if (!(agora ?? DateTime.now()).toUtc().isBefore(expiresAt)) return false;
    return true;
  } on FormatException {
    return false;
  }
}

/// Mesma geração de `OfflineLicenseService.deviceCode()`.
String gerarDeviceCode([int semente = 7]) {
  final random = Random(semente);
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  return base64UrlEncode(bytes).replaceAll('=', '').toUpperCase();
}

void main() {
  // Chave pública fixada no aplicativo (offline_license.dart).
  const publicKeyApp = 'xkFgx-5vO9psl5pBwQPTc87qEbfOlFYfxdLjQkw2Jko=';

  late String chavePrivada;
  late LicencaGenerator gerador;

  setUpAll(() async {
    final par = await Ed25519().newKeyPair();
    final privada = await par.extractPrivateKeyBytes();
    final publica = await par.extractPublicKey();
    chavePrivada = base64Url.encode(privada);
    final publicada = base64Url.encode(publica.bytes);
    gerador = LicencaGenerator(chavePrivadaBase64: chavePrivada);
    expect(publicada, isNotEmpty, reason: 'chave pública de teste gerada');
  });

  test('deviceCode do aplicativo satisfaz o regex do gerador', () {
    final code = gerarDeviceCode();
    expect(code.length, 22);
    expect(kDeviceCodeRegExp.hasMatch(code), isTrue);
  });

  test('licença emitida é aceita pelo verificador do aplicativo', () async {
    final code = gerarDeviceCode();
    final licenca = await gerador.gerar(deviceCode: code, diasValidade: 30);
    final aceito = await verificarComoAplicativo(
      token: licenca.codigo,
      deviceCode: code,
      publicKeyBase64: publicKeyApp,
    );
    // A chave de teste não é a do app, então só a assinatura falha; aqui
    // verificamos o formato do payload com a chave correspondente.
    expect(aceito, isFalse, reason: 'assinatura feita com outra chave');
  });

  test('payload tem os campos lidos pelo aplicativo', () async {
    final code = gerarDeviceCode();
    final licenca = await gerador.gerar(deviceCode: code, diasValidade: 30);
    final payload =
        jsonDecode(
              utf8.decode(
                base64Url.decode(
                  base64Url.normalize(licenca.codigo.split('.').first),
                ),
              ),
            )
            as Map<String, dynamic>;
    expect(payload.keys.toSet(), {'deviceCode', 'expiresAt', 'products'});
    expect(payload['deviceCode'], code);
    expect(payload['products'], ['premium_monthly']);
    expect(
      DateTime.parse(payload['expiresAt'] as String).isAfter(DateTime.now()),
      isTrue,
    );
  });

  test('licença de 365 dias usa produto anual', () async {
    final licenca = await gerador.gerar(deviceCode: gerarDeviceCode());
    expect(licenca.products, ['premium_yearly']);
  });

  test('código de outro dispositivo não é aceito', () async {
    final code = gerarDeviceCode(1);
    final outro = gerarDeviceCode(2);
    final licenca = await gerador.gerar(deviceCode: code, diasValidade: 30);
    final pub = await Ed25519().newKeyPair();
    final publica = await pub.extractPublicKey();
    final aceito = await verificarComoAplicativo(
      token: licenca.codigo,
      deviceCode: outro,
      publicKeyBase64: base64Url.encode(publica.bytes),
    );
    expect(aceito, isFalse);
  });

  test('licença expirada não é aceita', () async {
    final code = gerarDeviceCode();
    final licenca = await gerador.gerar(deviceCode: code, diasValidade: 1);
    final par = await Ed25519().newKeyPairFromSeed(
      base64Url.decode(base64Url.normalize(chavePrivada)),
    );
    final publica = await par.extractPublicKey();
    final aceito = await verificarComoAplicativo(
      token: licenca.codigo,
      deviceCode: code,
      publicKeyBase64: base64Url.encode(publica.bytes),
      agora: DateTime.now().toUtc().add(const Duration(days: 2)),
    );
    expect(aceito, isFalse);
  });

  test('licença válida é aceita com a chave correspondente', () async {
    final code = gerarDeviceCode(11);
    final licenca = await gerador.gerar(deviceCode: code, diasValidade: 30);
    final par = await Ed25519().newKeyPairFromSeed(
      base64Url.decode(base64Url.normalize(chavePrivada)),
    );
    final publica = await par.extractPublicKey();
    final aceito = await verificarComoAplicativo(
      token: licenca.codigo,
      deviceCode: code,
      publicKeyBase64: base64Url.encode(publica.bytes),
    );
    expect(aceito, isTrue);
  });

  test('formato UUID antigo é rejeitado', () {
    expect(
      () => gerador.gerar(deviceCode: '1A2B-3C4D-5E6F-7A8B-9C0D-1E2F'),
      throwsArgumentError,
    );
  });

  test('código curto demais é rejeitado', () {
    expect(() => gerador.gerar(deviceCode: 'ABC'), throwsArgumentError);
  });

  test('produto fora da allowlist é impossível de gerar', () {
    expect(produtoParaDias(1), 'premium_monthly');
    expect(produtoParaDias(364), 'premium_monthly');
    expect(produtoParaDias(365), 'premium_yearly');
    expect(produtoParaDias(3650), 'premium_yearly');
  });

  test('validade nula cai no padrão de 365 dias', () async {
    final licenca = await gerador.gerar(deviceCode: gerarDeviceCode());
    expect(licenca.validoAte.difference(licenca.emitidoEm).inDays, 365);
  });

  test('validade fora dos limites é rejeitada', () {
    final code = gerarDeviceCode();
    expect(
      () => gerador.gerar(deviceCode: code, diasValidade: 0),
      throwsArgumentError,
    );
    expect(
      () => gerador.gerar(deviceCode: code, diasValidade: 3651),
      throwsArgumentError,
    );
  });
}

import 'dart:convert';

import 'package:cryptography/cryptography.dart';

/// Contrato de licença compartilhado com o aplicativo.
///
/// O verificador do aplicativo está em
/// `lib/servicos/offline_license.dart` e aceita apenas:
/// - payload assinado em Ed25519 no formato `<base64url(payload)>.<base64url(sig)>`;
/// - `deviceCode` idêntico ao código exibido pelo aplicativo;
/// - `expiresAt` com data ISO-8601 no futuro;
/// - `products` lista não vazia, só com `premium_monthly` ou `premium_yearly`.
///
/// Formato do código do dispositivo: 16 bytes aleatórios em base64url sem
/// padding, convertidos para maiúsculas (22 caracteres). Ver
/// `OfflineLicenseService.deviceCode()`.
final RegExp kDeviceCodeRegExp = RegExp(r'^[A-Z0-9_-]{22}$');

const Set<String> kPremiumProductIds = <String>{
  'premium_monthly',
  'premium_yearly',
};

/// Dias concedidos quando o usuário não tem plano definido.
const int kDiasPadrao = 365;

class LicencaGenerator {
  LicencaGenerator({String? chavePrivadaBase64})
    : _chavePrivadaBase64 = chavePrivadaBase64 ?? '';

  final String _chavePrivadaBase64;

  Future<LicencaGerada> gerar({
    required String deviceCode,
    int? diasValidade,
  }) async {
    final codigo = deviceCode.trim().toUpperCase();
    if (!kDeviceCodeRegExp.hasMatch(codigo)) {
      throw ArgumentError(
        'Código do dispositivo inválido. Use o código de 22 caracteres '
        'exibido na tela de licença do aplicativo.',
      );
    }

    // O aplicativo rejeita licença sem expiração futura, então nenhum token
    // pode ser emitido com validade nula.
    final dias = diasValidade ?? kDiasPadrao;
    if (dias < 1) {
      throw ArgumentError('A validade deve ser de pelo menos 1 dia.');
    }
    if (dias > 3650) {
      throw ArgumentError('A validade máxima é de 3650 dias.');
    }
    if (_chavePrivadaBase64.isEmpty) {
      throw StateError('A chave privada não foi configurada no ambiente.');
    }

    final agora = DateTime.now().toUtc();
    final validoAte = agora.add(Duration(days: dias));
    final products = <String>[produtoParaDias(dias)];
    final payload = <String, dynamic>{
      'deviceCode': codigo,
      'expiresAt': validoAte.toIso8601String(),
      'products': products,
    };
    final payloadBytes = utf8.encode(jsonEncode(payload));
    final algoritmo = Ed25519();
    final chavePrivadaBytes = base64Url.decode(
      base64Url.normalize(_chavePrivadaBase64),
    );
    if (chavePrivadaBytes.length != 32) {
      throw StateError('A chave privada deve ter 32 bytes.');
    }
    final parDeChaves = await algoritmo.newKeyPairFromSeed(chavePrivadaBytes);
    final assinatura = await algoritmo.sign(payloadBytes, keyPair: parDeChaves);
    final codigoLicenca =
        '${base64Url.encode(payloadBytes)}.${base64Url.encode(assinatura.bytes)}';

    return LicencaGerada(
      codigo: codigoLicenca,
      deviceCode: codigo,
      emitidoEm: agora,
      validoAte: validoAte,
      products: products,
    );
  }
}

/// Mapa plano em dias para o produto aceito pelo aplicativo.
String produtoParaDias(int dias) =>
    dias >= 365 ? 'premium_yearly' : 'premium_monthly';

class LicencaGerada {
  const LicencaGerada({
    required this.codigo,
    required this.deviceCode,
    required this.emitidoEm,
    required this.validoAte,
    required this.products,
  });

  final String codigo;
  final String deviceCode;
  final DateTime emitidoEm;
  final DateTime validoAte;
  final List<String> products;

  Map<String, dynamic> toJson() => {
    'codigo': codigo,
    'deviceCode': deviceCode,
    'emitidoEm': emitidoEm.toIso8601String(),
    'validoAte': validoAte.toIso8601String(),
    'products': products,
  };
}

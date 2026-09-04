import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/servicos/licenca_service.dart';

String codigoComPayload(Map<String, Object?> payload) {
  final payloadBase64 = base64Url.encode(utf8.encode(jsonEncode(payload)));
  final assinaturaBase64 = base64Url.encode(List<int>.filled(64, 0));
  return '$payloadBase64.$assinaturaBase64';
}

void main() {
  test('rejeita payload sem a versão atual do protocolo', () async {
    final codigo = codigoComPayload({
      'deviceHash': 'qualquer',
      'validoAte': null,
    });

    expect(await LicencaService.validarLicenca(codigo), isFalse);
  });

  test('rejeita payload com keyId desconhecido', () async {
    final codigo = codigoComPayload({
      'version': 2,
      'product': 'tracker_editais',
      'keyId': 'revogada-2024',
      'deviceHash': 'qualquer',
      'validoAte': null,
    });

    expect(await LicencaService.validarLicenca(codigo), isFalse);
  });

  test('rejeita assinatura com tamanho inválido', () async {
    final payload = base64Url.encode(utf8.encode(jsonEncode({
      'version': 2,
      'product': 'tracker_editais',
      'keyId': 'primary-2026',
    })));
    final codigo = '$payload.${base64Url.encode(<int>[0])}';

    expect(await LicencaService.validarLicenca(codigo), isFalse);
  });
}
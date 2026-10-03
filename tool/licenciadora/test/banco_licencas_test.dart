import 'dart:convert';

import 'package:ferramenta_gerar_licenca/banco_licencas.dart';
import 'package:test/test.dart';

void main() {
  test('rejeita URL PostgreSQL ausente', () async {
    await expectLater(
      BancoLicencas.conectar(databaseUrl: ''),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('converte colunas TIMESTAMPTZ em texto ISO-8601', () {
    final linha = linhaLicencasJson({
      'id': 1,
      'emitido_em': DateTime.utc(2026, 3, 4, 12),
      'valido_ate': null,
    });
    expect(linha['emitido_em'], '2026-03-04T12:00:00.000Z');
    expect(linha['valido_ate'], isNull);
    expect(linha['id'], 1);
    expect(() => jsonEncode(linha), returnsNormally);
  });
}

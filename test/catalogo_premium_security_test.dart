import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/servicos/catalogo_premium_security.dart';

void main() {
  test('rejeita catálogo sem envelope assinado e versionado', () async {
    expect(
      () => CatalogoPremiumSecurity.validarCatalogo({
        'version': 1,
        'payload': {'version': 1, 'editais': []},
      }),
      throwsA(isA<FormatException>()),
    );
  });

  test('rejeita arquivo cujo hash não corresponde ao catálogo', () async {
    expect(
      () => CatalogoPremiumSecurity.validarArquivo(
        Uint8List.fromList('conteúdo adulterado'.codeUnits),
        sha256Esperado:
            '0000000000000000000000000000000000000000000000000000000000000000',
        tamanhoEsperado: 'conteúdo adulterado'.length,
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('rejeita arquivo acima do tamanho declarado', () async {
    expect(
      () => CatalogoPremiumSecurity.validarArquivo(
        Uint8List.fromList([1, 2]),
        sha256Esperado:
            '0000000000000000000000000000000000000000000000000000000000000000',
        tamanhoEsperado: 1,
      ),
      throwsA(isA<FormatException>()),
    );
  });
}

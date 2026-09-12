import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/anki_import.dart';

void main() {
  test(
    'rejeita arquivo .apkg acima do limite antes de decodificar o ZIP',
    () async {
      final bytes = Uint8List(LimitesApkg.tamanhoMaximoArquivo + 1);

      expect(
        () => lerApkg(bytes, nomeArquivo: 'arquivo.apkg'),
        throwsA(
          isA<FormatException>().having(
            (erro) => erro.message,
            'mensagem',
            contains('excede o limite de 100 MB'),
          ),
        ),
      );
    },
  );

  test('mantém limites de expansão e quantidade de entradas definidos', () {
    expect(
      LimitesApkg.tamanhoMaximoDescompactado,
      greaterThan(LimitesApkg.tamanhoMaximoArquivo),
    );
    expect(
      LimitesApkg.tamanhoMaximoEntrada,
      lessThanOrEqualTo(LimitesApkg.tamanhoMaximoDescompactado),
    );
    expect(LimitesApkg.quantidadeMaximaEntradas, greaterThan(0));
    expect(LimitesApkg.quantidadeMaximaNotas, greaterThan(0));
  });
}

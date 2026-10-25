import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Lê uma resposta Premium sem acumular dados além do limite permitido.
Future<Uint8List> baixarPremiumLimitado(
  Uri uri, {
  required int limiteBytes,
  required Duration timeoutTotal,
  required Duration timeoutInatividade,
  http.Client? client,
}) async {
  final conexao = client ?? http.Client();
  final relogio = Stopwatch()..start();
  try {
    final resposta = await conexao
        .send(http.Request('GET', uri))
        .timeout(timeoutTotal);
    if (resposta.statusCode != 200) {
      throw Exception('HTTP ${resposta.statusCode}');
    }
    if (resposta.contentLength != null &&
        resposta.contentLength! > limiteBytes) {
      throw const FormatException(
        'Download premium excede o limite permitido.',
      );
    }

    final bytes = BytesBuilder(copy: false);
    final resultado = Completer<Uint8List>();
    late final StreamSubscription<List<int>> assinatura;
    assinatura = resposta.stream
        .timeout(timeoutInatividade)
        .listen(
          (chunk) {
            if (resultado.isCompleted) return;
            if (chunk.length > limiteBytes - bytes.length) {
              resultado.completeError(
                const FormatException(
                  'Download premium excede o limite permitido.',
                ),
              );
              return;
            }
            bytes.add(chunk);
          },
          onError: (Object erro, StackTrace stack) {
            if (!resultado.isCompleted) resultado.completeError(erro, stack);
          },
          onDone: () {
            if (!resultado.isCompleted) resultado.complete(bytes.takeBytes());
          },
        );
    try {
      return await resultado.future.timeout(timeoutTotal - relogio.elapsed);
    } finally {
      await assinatura.cancel();
    }
  } finally {
    conexao.close();
  }
}

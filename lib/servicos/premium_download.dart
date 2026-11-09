import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'catalogo_premium_security.dart';

/// Quantidade máxima de redirecionamentos seguidos em um download Premium.
const int maximoRedirecionamentosPremium = 3;

const Set<int> _statusRedirecionamento = {301, 302, 303, 307, 308};

/// Segue redirecionamentos manualmente: cada destino passa pela política de
/// origem antes de qualquer requisição, para que nenhum corpo seja baixado de
/// host não autorizado. No navegador o redirecionamento é resolvido pelo
/// próprio browser e não chega até aqui.
Future<http.StreamedResponse> _enviarSeguindoRedirecionamentos(
  http.Client conexao,
  Uri inicial, {
  required Duration timeoutTotal,
  required Stopwatch relogio,
  required bool Function(Uri destino) destinoPermitido,
}) async {
  var atual = inicial;
  for (var saltos = 0; ; saltos++) {
    final pedido = http.Request('GET', atual)..followRedirects = false;
    final resposta = await conexao
        .send(pedido)
        .timeout(timeoutTotal - relogio.elapsed);
    if (!_statusRedirecionamento.contains(resposta.statusCode)) {
      return resposta;
    }
    unawaited(resposta.stream.listen(null).cancel());

    if (saltos >= maximoRedirecionamentosPremium) {
      throw const FormatException('Redirecionamentos premium em excesso.');
    }
    final location = resposta.headers['location']?.trim() ?? '';
    final alvo = location.isEmpty ? null : Uri.tryParse(location);
    if (alvo == null) {
      throw const FormatException('Redirecionamento premium sem destino.');
    }
    final destino = atual.resolveUri(alvo);
    if (!destinoPermitido(destino)) {
      throw const FormatException(
        'Redirecionamento premium para destino não autorizado.',
      );
    }
    atual = destino;
  }
}

/// Lê uma resposta Premium sem acumular dados além do limite permitido.
Future<Uint8List> baixarPremiumLimitado(
  Uri uri, {
  required int limiteBytes,
  required Duration timeoutTotal,
  required Duration timeoutInatividade,
  http.Client? client,
  bool Function(Uri destino) destinoPermitido =
      CatalogoPremiumSecurity.destinoDownloadPermitido,
}) async {
  final conexao = client ?? http.Client();
  final relogio = Stopwatch()..start();
  try {
    final resposta = await _enviarSeguindoRedirecionamentos(
      conexao,
      uri,
      timeoutTotal: timeoutTotal,
      relogio: relogio,
      destinoPermitido: destinoPermitido,
    );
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

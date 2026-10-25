import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:tracker_editais/servicos/premium_download.dart';

class _ClienteDeTeste extends http.BaseClient {
  _ClienteDeTeste(this.responder);

  final Future<http.StreamedResponse> Function() responder;
  bool fechado = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => responder();

  @override
  void close() {
    fechado = true;
  }
}

void main() {
  final uri = Uri.parse('https://example.com/catalog.json');
  const total = Duration(milliseconds: 150);
  const inatividade = Duration(milliseconds: 40);

  Future<Uint8List> baixar(_ClienteDeTeste client, {int limite = 4}) =>
      baixarPremiumLimitado(
        uri,
        limiteBytes: limite,
        timeoutTotal: total,
        timeoutInatividade: inatividade,
        client: client,
      );

  test('aceita corpo dentro do limite e fecha conexão', () async {
    final client = _ClienteDeTeste(
      () async => http.StreamedResponse(
        Stream.fromIterable([
          <int>[1, 2],
          <int>[3, 4],
        ]),
        200,
        contentLength: 4,
      ),
    );

    expect(await baixar(client), [1, 2, 3, 4]);
    expect(client.fechado, isTrue);
  });

  test(
    'rejeita Content-Length acima do limite antes de consumir o corpo',
    () async {
      var chunksLidos = 0;
      Stream<List<int>> corpo() async* {
        chunksLidos++;
        yield [1];
      }

      final client = _ClienteDeTeste(
        () async => http.StreamedResponse(corpo(), 200, contentLength: 5),
      );

      await expectLater(baixar(client), throwsFormatException);
      expect(chunksLidos, 0);
      expect(client.fechado, isTrue);
    },
  );

  test('interrompe chunks acima do limite sem ler o próximo', () async {
    var chunksLidos = 0;
    Stream<List<int>> corpo() async* {
      chunksLidos++;
      yield [1, 2, 3];
      chunksLidos++;
      yield [4, 5];
      chunksLidos++;
      yield [6];
    }

    final client = _ClienteDeTeste(
      () async => http.StreamedResponse(corpo(), 200),
    );

    await expectLater(baixar(client), throwsFormatException);
    expect(chunksLidos, 2);
    expect(client.fechado, isTrue);
  });

  test('não confia em Content-Length falso menor que o corpo', () async {
    final client = _ClienteDeTeste(
      () async => http.StreamedResponse(
        Stream.fromIterable([
          <int>[1, 2, 3],
          <int>[4, 5],
        ]),
        200,
        contentLength: 2,
      ),
    );

    await expectLater(baixar(client), throwsFormatException);
    expect(client.fechado, isTrue);
  });

  test('rejeita resposta sem Content-Length que ultrapassa limite', () async {
    final client = _ClienteDeTeste(
      () async => http.StreamedResponse(Stream.value([1, 2, 3, 4, 5]), 200),
    );

    await expectLater(baixar(client), throwsFormatException);
  });

  test('timeout de inatividade interrompe corpo parado', () async {
    final client = _ClienteDeTeste(
      () async => http.StreamedResponse(
        Stream<List<int>>.multi((controller) {
          controller.add([1]);
        }),
        200,
      ),
    );

    await expectLater(baixar(client), throwsA(isA<TimeoutException>()));
    expect(client.fechado, isTrue);
  });

  test('timeout total interrompe fluxo ativo indefinidamente', () async {
    final controller = StreamController<List<int>>();
    final timer = Timer.periodic(const Duration(milliseconds: 10), (_) {
      controller.add(const []);
    });
    addTearDown(() async {
      timer.cancel();
      await controller.close();
    });
    final client = _ClienteDeTeste(
      () async => http.StreamedResponse(controller.stream, 200),
    );

    await expectLater(baixar(client), throwsA(isA<TimeoutException>()));
    expect(client.fechado, isTrue);
  });

  test('timeout total inclui espera pelos headers', () async {
    final client = _ClienteDeTeste(
      () => Completer<http.StreamedResponse>().future,
    );

    await expectLater(baixar(client), throwsA(isA<TimeoutException>()));
    expect(client.fechado, isTrue);
  });

  test('rejeita HTTP não 200 sem ler corpo', () async {
    var chunksLidos = 0;
    Stream<List<int>> corpo() async* {
      chunksLidos++;
      yield [1];
    }

    final client = _ClienteDeTeste(
      () async => http.StreamedResponse(corpo(), 404),
    );

    await expectLater(baixar(client), throwsException);
    expect(chunksLidos, 0);
  });
}

import 'dart:async';
import 'dart:io';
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

  group('servidor HTTP local', () {
    late HttpServer autorizado;
    late HttpServer proibido;
    var pedidosProibidos = 0;

    setUp(() async {
      pedidosProibidos = 0;
      proibido = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      proibido.listen((pedido) {
        pedidosProibidos++;
        pedido.response.write('segredo');
        pedido.response.close();
      });
      autorizado = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      autorizado.listen((pedido) {
        final resposta = pedido.response;
        switch (pedido.uri.path) {
          case '/interno':
            resposta.statusCode = 302;
            resposta.headers.set('location', '/final');
          case '/externo':
            resposta.statusCode = 307;
            resposta.headers.set(
              'location',
              'http://127.0.0.1:${proibido.port}/a',
            );
          default:
            resposta.write('ok');
        }
        resposta.close();
      });
    });

    tearDown(() async {
      await autorizado.close(force: true);
      await proibido.close(force: true);
    });

    Future<Uint8List> baixarLocal(String caminho) => baixarPremiumLimitado(
      Uri.parse('http://127.0.0.1:${autorizado.port}$caminho'),
      limiteBytes: 16,
      timeoutTotal: const Duration(seconds: 5),
      timeoutInatividade: const Duration(seconds: 2),
      destinoPermitido: (destino) => destino.port == autorizado.port,
    );

    test('segue 302 autorizado', () async {
      expect(await baixarLocal('/interno'), 'ok'.codeUnits);
    });

    test('não contata o destino proibido em 307', () async {
      await expectLater(
        baixarLocal('/externo'),
        throwsA(isA<FormatException>()),
      );
      expect(pedidosProibidos, 0);
    });
  });

  group('redirecionamentos', () {
    final painel = Uri.parse('https://api.tapiocageek.com.br/arquivo.json');
    const origem =
        'https://raw.githubusercontent.com/michel-softwares/Editais-Premium/main/a.json';

    http.StreamedResponse redirecionar(String destino, {int status = 302}) =>
        http.StreamedResponse(
          const Stream.empty(),
          status,
          headers: {'location': destino},
        );

    http.StreamedResponse corpoOk() => http.StreamedResponse(
      Stream.fromIterable([
        [1, 2],
      ]),
      200,
    );

    Future<Uint8List> baixarDoPainel(_ClienteRoteado client) =>
        baixarPremiumLimitado(
          painel,
          limiteBytes: 4,
          timeoutTotal: total,
          timeoutInatividade: inatividade,
          client: client,
        );

    test('segue redirecionamento dentro da allowlist', () async {
      final client = _ClienteRoteado({
        painel.toString(): () => redirecionar(origem, status: 307),
        origem: corpoOk,
      });

      expect(await baixarDoPainel(client), [1, 2]);
      expect(client.pedidos, [painel.toString(), origem]);
      expect(client.seguiuSozinho, isFalse);
    });

    test('resolve Location relativa contra a URL atual', () async {
      final client = _ClienteRoteado({
        painel.toString(): () => redirecionar('/outro.json'),
        'https://api.tapiocageek.com.br/outro.json': corpoOk,
      });

      expect(await baixarDoPainel(client), [1, 2]);
    });

    for (final destino in [
      'https://evil.example/a.json',
      'http://api.tapiocageek.com.br/a.json',
      'https://api.tapiocageek.com.br:8443/a.json',
      'https://user:senha@api.tapiocageek.com.br/a.json',
      '//evil.example/a.json',
      'https://raw.githubusercontent.com/outro/repo/a.json',
    ]) {
      test('não requisita destino proibido: $destino', () async {
        final client = _ClienteRoteado({
          painel.toString(): () => redirecionar(destino),
        });

        await expectLater(
          baixarDoPainel(client),
          throwsA(isA<FormatException>()),
        );
        expect(client.pedidos, [painel.toString()]);
        expect(client.fechado, isTrue);
      });
    }

    test('rejeita Location ausente', () async {
      final client = _ClienteRoteado({
        painel.toString(): () =>
            http.StreamedResponse(const Stream.empty(), 302),
      });

      await expectLater(
        baixarDoPainel(client),
        throwsA(isA<FormatException>()),
      );
    });

    test('interrompe cadeia acima do limite de saltos', () async {
      final client = _ClienteRoteado({
        painel.toString(): () => redirecionar(painel.toString()),
      });

      await expectLater(
        baixarDoPainel(client),
        throwsA(isA<FormatException>()),
      );
      expect(client.pedidos, hasLength(maximoRedirecionamentosPremium + 1));
    });
  });
}

class _ClienteRoteado extends http.BaseClient {
  _ClienteRoteado(this.rotas);

  final Map<String, http.StreamedResponse Function()> rotas;
  final List<String> pedidos = [];
  bool seguiuSozinho = false;
  bool fechado = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    pedidos.add(request.url.toString());
    if (request.followRedirects) seguiuSozinho = true;
    final rota = rotas[request.url.toString()];
    if (rota == null) throw StateError('Rota inesperada: ${request.url}');
    return rota();
  }

  @override
  void close() {
    fechado = true;
  }
}

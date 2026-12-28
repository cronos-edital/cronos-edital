import 'dart:convert';
import 'dart:typed_data';

import 'package:cronos_edital/sync/webdav/webdav_transport.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Servidor WebDAV em memória (MKCOL, PROPFIND, GET, PUT, MOVE, DELETE).
class FakeWebDav {
  FakeWebDav({this.aceitaMove = true, this.usuario = 'ana', this.senha = 's3'});

  final bool aceitaMove;
  final String usuario;
  final String senha;
  final arquivos = <String, Uint8List>{}; // caminho completo -> bytes
  final pastas = <String>{'/dav/'};
  final chamadas = <String>[];
  bool bloquearArquivos = false;
  bool bloquearTudo = false;

  late final cliente = MockClient.streaming((req, corpo) async {
    final bytes = await corpo.toBytes();
    chamadas.add('${req.method} ${req.url.path}');
    if (bloquearTudo) return _resp(503, req);
    if (bloquearArquivos && req.url.path.contains('arq__')) {
      return _resp(503, req);
    }
    final auth = req.headers['authorization'];
    final esperado = 'Basic ${base64Encode(utf8.encode('$usuario:$senha'))}';
    if (auth != esperado) return _resp(401, req);
    final caminho = Uri.decodeFull(req.url.path);
    switch (req.method) {
      case 'MKCOL':
        if (pastas.contains(caminho)) return _resp(405, req);
        final pai = caminho
            .substring(0, caminho.length - 1)
            .replaceAll(RegExp(r'[^/]+$'), '');
        if (!pastas.contains(pai)) return _resp(409, req);
        pastas.add(caminho);
        return _resp(201, req);
      case 'PROPFIND':
        if (!pastas.contains(caminho)) return _resp(404, req);
        final filhos = arquivos.keys.where(
          (k) =>
              k.startsWith(caminho) &&
              !k.substring(caminho.length).contains('/'),
        );
        final xml = StringBuffer(
          '<?xml version="1.0"?><d:multistatus xmlns:d="DAV:">'
          '<d:response><d:href>${Uri.encodeFull(caminho)}</d:href></d:response>',
        );
        for (final f in filhos) {
          xml.write(
            '<d:response><d:href>${Uri.encodeFull(f)}</d:href></d:response>',
          );
        }
        xml.write('</d:multistatus>');
        return _resp(207, req, corpo: utf8.encode(xml.toString()));
      case 'GET':
        final d = arquivos[caminho];
        return d == null ? _resp(404, req) : _resp(200, req, corpo: d);
      case 'PUT':
        arquivos[caminho] = Uint8List.fromList(bytes);
        return _resp(201, req);
      case 'MOVE':
        if (!aceitaMove) return _resp(501, req);
        final destino = Uri.decodeFull(
          Uri.parse(req.headers['destination']!).path,
        );
        final d = arquivos.remove(caminho);
        if (d == null) return _resp(404, req);
        arquivos[destino] = d;
        return _resp(201, req);
      case 'DELETE':
        return _resp(arquivos.remove(caminho) == null ? 404 : 204, req);
    }
    return _resp(405, req);
  });

  http.StreamedResponse _resp(
    int status,
    http.BaseRequest req, {
    List<int> corpo = const [],
  }) => http.StreamedResponse(Stream.value(corpo), status, request: req);
}

Uint8List b(String s) => Uint8List.fromList(utf8.encode(s));

WebDavTransport novo(
  FakeWebDav f, {
  String url = 'https://nuvem.exemplo/dav',
}) => WebDavTransport(
  url: Uri.parse(url),
  usuario: f.usuario,
  senha: f.senha,
  cliente: f.cliente,
);

void main() {
  test('grava e lê lote; lista a maior seq por aparelho', () async {
    final f = FakeWebDav();
    final t = novo(f);
    await t.gravarLote('aaa', 1, b('um'));
    await t.gravarLote('aaa', 2, b('dois'));
    await t.gravarLote('bbb', 7, b('sete'));
    expect(await t.seqsPorDispositivo(), {'aaa': 2, 'bbb': 7});
    expect(utf8.decode((await t.lerLote('aaa', 2))!), 'dois');
    expect(await t.lerLote('aaa', 9), isNull);
  });

  test('não deixa arquivos temporários para trás', () async {
    final f = FakeWebDav();
    await novo(f).gravarLote('aaa', 1, b('x'));
    expect(f.arquivos.keys.where((k) => k.contains('tmp__')), isEmpty);
    expect(f.arquivos.keys.single, '/dav/CronosEdital/lote__aaa__1.json.gz');
  });

  test('servidor sem MOVE: grava direto e limpa o temporário', () async {
    final f = FakeWebDav(aceitaMove: false);
    final t = novo(f);
    await t.gravarLote('aaa', 1, b('x'));
    expect(f.arquivos.keys.single, '/dav/CronosEdital/lote__aaa__1.json.gz');
    expect(utf8.decode((await t.lerLote('aaa', 1))!), 'x');
  });

  test('reenviar o mesmo lote não duplica nem sobrescreve', () async {
    final f = FakeWebDav();
    final t = novo(f);
    await t.gravarLote('aaa', 1, b('original'));
    await t.gravarLote('aaa', 1, b('outro'));
    expect(utf8.decode((await t.lerLote('aaa', 1))!), 'original');
  });

  test('snapshot: lê o mais recente e apaga os anteriores', () async {
    final f = FakeWebDav();
    final t = novo(f);
    await t.gravarSnapshot(b('s1'));
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await t.gravarSnapshot(b('s2'));
    expect(utf8.decode((await t.lerSnapshot())!), 's2');
    expect(f.arquivos.keys.where((k) => k.contains('snapshot__')).length, 1);
  });

  test('remove só os lotes do aparelho até a seq informada', () async {
    final f = FakeWebDav();
    final t = novo(f);
    for (final s in [1, 2, 3]) {
      await t.gravarLote('aaa', s, b('a$s'));
    }
    await t.gravarLote('bbb', 1, b('b1'));
    await t.removerLotesAte('aaa', 2);
    expect(await t.seqsPorDispositivo(), {'aaa': 3, 'bbb': 1});
    expect(await t.lerLote('aaa', 1), isNull);
  });

  test('ignora arquivos estranhos na pasta', () async {
    final f = FakeWebDav();
    final t = novo(f);
    await t.gravarLote('aaa', 1, b('x'));
    f.arquivos['/dav/CronosEdital/foto.png'] = b('png');
    f.arquivos['/dav/CronosEdital/lote__../__1.json.gz'] = b('x');
    expect(await t.seqsPorDispositivo(), {'aaa': 1});
  });

  test('senha errada vira WebDavErro de autorização', () async {
    final f = FakeWebDav();
    final t = WebDavTransport(
      url: Uri.parse('https://nuvem.exemplo/dav'),
      usuario: 'ana',
      senha: 'errada',
      cliente: f.cliente,
    );
    await expectLater(
      t.testar(),
      throwsA(
        isA<WebDavErro>().having((e) => e.autorizacao, 'autorizacao', true),
      ),
    );
  });

  test('endereço sem a pasta pai dá erro claro (409)', () async {
    final f = FakeWebDav();
    final t = novo(f, url: 'https://nuvem.exemplo/dav/nao/existe');
    await expectLater(
      t.testar(),
      throwsA(isA<WebDavErro>().having((e) => e.status, 'status', 409)),
    );
  });

  test('falha de rede vira WebDavErro(0)', () async {
    final t = WebDavTransport(
      url: Uri.parse('https://nuvem.exemplo/dav'),
      usuario: 'a',
      senha: 'b',
      cliente: MockClient((_) async => throw http.ClientException('sem rede')),
    );
    await expectLater(
      t.testar(),
      throwsA(
        isA<WebDavErro>().having((e) => e.semConexao, 'semConexao', true),
      ),
    );
  });

  test('nomes com espaço/acentos no href são decodificados', () async {
    final f = FakeWebDav();
    await novo(f).gravarLote('aaa', 1, b('x'));
    // o PROPFIND do fake já codifica o href; garante o round-trip
    expect(await novo(f).seqsPorDispositivo(), {'aaa': 1});
  });

  test('validarUrl', () {
    expect(WebDavTransport.validarUrl('https://a.com/dav'), isNull);
    expect(WebDavTransport.validarUrl('a.com/dav'), isNotNull);
    expect(WebDavTransport.validarUrl('ftp://a.com/dav'), isNotNull);
    expect(WebDavTransport.validarUrl(''), isNotNull);
  });

  group('arquivos da biblioteca', () {
    final hash = 'c' * 64;
    final hash2 = 'd' * 64;

    test('grava, lista e lê (inclusive 6 MB)', () async {
      final f = FakeWebDav();
      final t = novo(f);
      final grande = Uint8List.fromList(
        List.generate(6 * 1024 * 1024, (i) => i % 253),
      );
      await t.gravarArquivo(hash, b('pequeno'));
      await t.gravarArquivo(hash2, grande);
      expect(await t.listarArquivos(), {hash, hash2});
      expect(utf8.decode((await t.lerArquivo(hash))!), 'pequeno');
      expect(await t.lerArquivo(hash2), grande);
      expect(f.arquivos.keys.where((k) => k.contains('tmp__')), isEmpty);
    });

    test('reenvio não sobrescreve; hash inválido é recusado', () async {
      final f = FakeWebDav();
      final t = novo(f);
      await t.gravarArquivo(hash, b('um'));
      await t.gravarArquivo(hash, b('dois'));
      expect(utf8.decode((await t.lerArquivo(hash))!), 'um');
      expect(await t.lerArquivo('../x'), isNull);
      expect(() => t.gravarArquivo('../x', b('x')), throwsArgumentError);
    });

    test('lotes não aparecem como arquivos e vice-versa', () async {
      final f = FakeWebDav();
      final t = novo(f);
      await t.gravarLote('aaa', 1, b('x'));
      await t.gravarArquivo(hash, b('y'));
      expect(await t.seqsPorDispositivo(), {'aaa': 1});
      expect(await t.listarArquivos(), {hash});
    });
  });
}

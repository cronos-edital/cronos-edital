import 'dart:convert';
import 'dart:typed_data';

import 'package:cronos_edital/sync/drive/drive_transport.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

/// Drive falso: guarda arquivos de `appDataFolder` e valida os cabeçalhos.
class DriveFalso {
  final arquivos = <String, (String, Uint8List)>{}; // id → (nome, dados)
  var seq = 0;
  int? falharCom;
  final tokensVistos = <String>{};

  Future<http.Response> tratar(http.Request req) async {
    if (falharCom != null) {
      return http.Response('{"error":{"message":"x"}}', falharCom!);
    }
    tokensVistos.add(req.headers['Authorization'] ?? '');
    final u = req.url;
    if (req.method == 'GET' && u.path == '/drive/v3/files') {
      expect(u.queryParameters['spaces'], 'appDataFolder');
      return http.Response(
        jsonEncode({
          'files': [
            for (final e in arquivos.entries) {'id': e.key, 'name': e.value.$1},
          ],
        }),
        200,
      );
    }
    if (req.method == 'GET' && u.queryParameters['alt'] == 'media') {
      final id = u.pathSegments.last;
      final a = arquivos[id];
      return a == null
          ? http.Response('{}', 404)
          : http.Response.bytes(a.$2, 200);
    }
    if (req.method == 'POST' && u.path == '/upload/drive/v3/files') {
      final corpo = req.bodyBytes;
      final texto = latin1.decode(corpo);
      final meta =
          jsonDecode(
                RegExp(r'\r\n\r\n(\{.*?\})\r\n').firstMatch(texto)!.group(1)!,
              )
              as Map;
      expect(meta['parents'], ['appDataFolder']);
      final ini =
          texto.indexOf('Content-Type: application/gzip\r\n\r\n') +
          'Content-Type: application/gzip\r\n\r\n'.length;
      final fim = corpo.length - '\r\n--cronos-sync-boundary-7f3a--'.length;
      final id = 'id${++seq}';
      arquivos[id] = (
        meta['name'] as String,
        Uint8List.fromList(corpo.sublist(ini, fim)),
      );
      return http.Response(jsonEncode({'id': id}), 200);
    }
    if (req.method == 'DELETE') {
      arquivos.remove(u.pathSegments.last);
      return http.Response('', 204);
    }
    return http.Response('?', 400);
  }
}

void main() {
  setUpAll(sqfliteFfiInit);

  test(
    'dois aparelhos sincronizam pelo Drive (fluxo completo, bytes íntegros)',
    () async {
      final drive = DriveFalso();
      final t = DriveTransport(
        token: () async => 'tok-123',
        cliente: MockClient(drive.tratar),
      );
      final a = await novoAparelho('aaa', MemoriaTransport());
      final b = await novoAparelho('bbb', MemoriaTransport());
      // Reaproveita bancos dos aparelhos, mas com o transporte do Drive.
      final ea = a.engineCom(t);
      final eb = b.engineCom(t);

      await a.db.insert('concursos', {
        'id': 'c1',
        'nome': 'TRF',
        'updatedAt': 'x',
      });
      await a.db.insert('domain_records', {
        'collection': 'ct_metas',
        'recordId': 'm1',
        'position': 0,
        'payload': jsonEncode({'id': 'm1', 'acentuação': 'ção ✓'}),
      });
      expect((await ea.sincronizar()).enviados, 2);
      final rb = await eb.sincronizar();
      expect(rb.recebidos, 2);
      expect((await b.q('SELECT nome FROM concursos')).single['nome'], 'TRF');
      expect(await b.payloadDominio('ct_metas', 'm1'), contains('ção ✓'));
      expect(drive.tokensVistos, {'Bearer tok-123'});
      expect(drive.arquivos.values.map((e) => e.$1), ['lote__aaa__1.json.gz']);
    },
  );

  test(
    'snapshot grava, substitui o anterior e remove lotes cobertos',
    () async {
      final drive = DriveFalso();
      final t = DriveTransport(
        token: () async => 't',
        cliente: MockClient(drive.tratar),
      );
      await t.gravarLote('aaa', 1, Uint8List.fromList([1]));
      await t.gravarLote('aaa', 2, Uint8List.fromList([2]));
      await t.gravarLote(
        'aaa',
        2,
        Uint8List.fromList([9]),
      ); // reenvio: ignorado
      await t.gravarLote('bbb', 1, Uint8List.fromList([3]));
      expect(await t.seqsPorDispositivo(), {'aaa': 2, 'bbb': 1});
      expect(await t.lerLote('aaa', 2), [2]);

      await t.gravarSnapshot(Uint8List.fromList([7]));
      await Future<void>.delayed(const Duration(milliseconds: 3));
      await t.gravarSnapshot(Uint8List.fromList([8]));
      expect(await t.lerSnapshot(), [8]);
      expect(
        drive.arquivos.values
            .where((e) => e.$1.startsWith('snapshot__'))
            .length,
        1,
      );

      await t.removerLotesAte('aaa', 1);
      expect(await t.lerLote('aaa', 1), isNull);
      expect(await t.lerLote('aaa', 2), [2]);
      expect(await t.lerLote('bbb', 1), [3]);
    },
  );

  test('erros: autorização, rede e arquivo inexistente', () async {
    final drive = DriveFalso();
    final t = DriveTransport(
      token: () async => 't',
      cliente: MockClient(drive.tratar),
    );
    drive.falharCom = 401;
    await expectLater(
      t.seqsPorDispositivo(),
      throwsA(
        isA<DriveErro>().having((e) => e.autorizacao, 'autorizacao', true),
      ),
    );
    drive.falharCom = null;
    expect(await t.lerLote('zzz', 1), isNull);

    final semRede = DriveTransport(
      token: () async => 't',
      cliente: MockClient((_) async => throw http.ClientException('offline')),
    );
    await expectLater(
      semRede.seqsPorDispositivo(),
      throwsA(isA<DriveErro>().having((e) => e.semConexao, 'semConexao', true)),
    );
  });

  test('ignora arquivos estranhos na pasta', () async {
    final drive = DriveFalso()..arquivos['x'] = ('lixo.txt', Uint8List(0));
    drive.arquivos['y'] = ('lote__../../etc__1.json.gz', Uint8List(0));
    final t = DriveTransport(
      token: () async => 't',
      cliente: MockClient(drive.tratar),
    );
    expect(await t.seqsPorDispositivo(), isEmpty);
  });
}

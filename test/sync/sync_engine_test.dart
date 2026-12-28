import 'dart:typed_data';

import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:cronos_edital/sync/core/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

Future<void> concurso(Aparelho a, String id, String nome) => a.db.insert(
  'concursos',
  {'id': id, 'nome': nome, 'updatedAt': 'x'},
  conflictAlgorithm: ConflictAlgorithm.replace,
);

Future<void> dominio(
  Aparelho a,
  String col,
  String id,
  Map<String, dynamic> p,
) => a.db.insert('domain_records', {
  'collection': col,
  'recordId': id,
  'position': 0,
  'payload': jsonEncode({'id': id, ...p}),
}, conflictAlgorithm: ConflictAlgorithm.replace);

/// Os gatilhos carimbam com o relógio real (ms); separa ações dependentes de ordem.
Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 8));

void main() {
  setUpAll(sqfliteFfiInit);

  late MemoriaTransport t;
  late Aparelho a;
  late Aparelho b;

  setUp(() async {
    t = MemoriaTransport();
    a = await novoAparelho('aaa', t);
    b = await novoAparelho('bbb', t);
  });

  test('registro criado em A chega em B (tabela e domain_records)', () async {
    await concurso(a, 'c1', 'TRF');
    await dominio(a, 'ct_flashcards', 'f1', {'deckId': 'd1', 'frente': 'x'});
    await dominio(a, 'ct_flashcard_decks', 'd1', {'nome': 'Deck'});
    final ra = await a.sync();
    expect(ra.enviados, 3);
    expect(ra.enviadosPorColecao, {
      'ct_concursos': 1,
      'ct_flashcards': 1,
      'ct_flashcard_decks': 1,
    });

    final rb = await b.sync();
    expect(rb.recebidos, 3);
    expect(rb.recebidosPorColecao['ct_flashcards'], 1);
    expect(
      (await b.q('SELECT nome FROM concursos WHERE id = ?', [
        'c1',
      ])).single['nome'],
      'TRF',
    );
    expect(await b.payloadDominio('ct_flashcards', 'f1'), isNotNull);
  });

  test('aplicar um lote não gera eco (B não reenvia o que recebeu)', () async {
    await concurso(a, 'c1', 'TRF');
    await a.sync();
    await b.sync();
    final rb2 = await b.sync();
    expect(rb2.enviados, 0);
    expect(t.lotes['bbb'], isNull);
  });

  test('idempotência: aplicar o mesmo lote duas vezes não muda nada', () async {
    await concurso(a, 'c1', 'TRF');
    await a.sync();
    await b.sync();
    await b.store.salvarConfiguracao('sync.visto.aaa', '0');
    final r = await b.sync();
    expect(r.recebidos, 0);
    expect(r.ignorados, greaterThan(0));
    expect((await b.q('SELECT COUNT(*) n FROM concursos')).single['n'], 1);
  });

  test(
    'edição concorrente: vence a mais recente (HLC), nos dois sentidos',
    () async {
      await concurso(a, 'c1', 'v0');
      await a.sync();
      await b.sync();
      await concurso(a, 'c1', 'editado em A');
      await tick();
      await concurso(b, 'c1', 'editado em B depois');
      await a.sync();
      await b.sync();
      await a.sync();
      final na = (await a.q('SELECT nome FROM concursos')).single['nome'];
      final nb = (await b.q('SELECT nome FROM concursos')).single['nome'];
      expect(na, nb);
      expect(na, 'editado em B depois');
    },
  );

  test('exclusão propaga e não ressuscita', () async {
    await dominio(a, 'ct_metas', 'm1', {'t': 1});
    await a.sync();
    await b.sync();
    await a.db.delete(
      'domain_records',
      where: 'recordId = ?',
      whereArgs: ['m1'],
    );
    await a.sync();
    await b.sync();
    expect(await b.payloadDominio('ct_metas', 'm1'), isNull);
    await a.sync();
    await b.sync();
    expect(await b.payloadDominio('ct_metas', 'm1'), isNull);
  });

  test(
    'exclusão posterior vence edição anterior; edição posterior vence exclusão',
    () async {
      await dominio(a, 'ct_metas', 'm1', {'t': 1});
      await a.sync();
      await b.sync();
      await dominio(b, 'ct_metas', 'm1', {'t': 2});
      await tick();
      await a.db.delete(
        'domain_records',
        where: 'recordId = ?',
        whereArgs: ['m1'],
      );
      await b.sync(); // edição de B publicada primeiro
      await a.sync(); // exclusão de A é posterior no relógio
      await b.sync();
      expect(await a.payloadDominio('ct_metas', 'm1'), isNull);
      expect(await b.payloadDominio('ct_metas', 'm1'), isNull);

      await tick();
      await dominio(b, 'ct_metas', 'm1', {'t': 3}); // recria depois
      await b.sync();
      await a.sync();
      expect(await a.payloadDominio('ct_metas', 'm1'), contains('"t":3'));
    },
  );

  test('exclusão em cascata de concurso leva matérias e sessões', () async {
    await concurso(a, 'c1', 'TRF');
    await a.db.insert('materias', {
      'id': 'm1',
      'concursoId': 'c1',
      'nome': 'Port',
      'updatedAt': 'x',
    });
    await a.db.insert('sessoes', {
      'id': 's1',
      'concursoId': 'c1',
      'materiaId': 'm1',
      'duracaoSegundos': 60,
      'updatedAt': 'x',
    });
    await a.sync();
    await b.sync();
    expect((await b.q('SELECT COUNT(*) n FROM sessoes')).single['n'], 1);

    await a.db.delete('sessoes', where: 'concursoId = ?', whereArgs: ['c1']);
    await a.db.delete('materias', where: 'concursoId = ?', whereArgs: ['c1']);
    await a.db.delete('concursos', where: 'id = ?', whereArgs: ['c1']);
    await a.sync();
    await b.sync();
    for (final tab in ['concursos', 'materias', 'sessoes']) {
      expect(
        (await b.q('SELECT COUNT(*) n FROM $tab')).single['n'],
        0,
        reason: tab,
      );
    }
  });

  test('filho sem pai fica retido e é aplicado quando o pai chega', () async {
    await concurso(a, 'c1', 'TRF');
    await a.db.insert('materias', {
      'id': 'm1',
      'concursoId': 'c1',
      'nome': 'Port',
      'updatedAt': 'x',
    });
    // pai e filho em lotes separados, filho primeiro
    await a.engine.sincronizar();
    final lote = t.lotes['aaa']![1]!;
    final doc = jsonDecode(utf8.decode(GZipDecoder().decodeBytes(lote))) as Map;
    final ops = (doc['ops'] as List).cast<Map>();
    Map<String, dynamic> lotePara(int seq, List<Map> o) => {
      ...doc.cast<String, dynamic>(),
      'seq': seq,
      'ops': o,
    };
    List<int> gz(Map m) => GZipEncoder().encode(utf8.encode(jsonEncode(m)));
    t.lotes['aaa'] = {
      1:
          gz(lotePara(1, ops.where((o) => o['c'] == 'ct_materias').toList()))
              as dynamic,
      2:
          gz(lotePara(2, ops.where((o) => o['c'] == 'ct_concursos').toList()))
              as dynamic,
    }.map((k, v) => MapEntry(k, Uint8List.fromList(v as List<int>)));
    final r1 = await b.sync();
    // aplicado na ordem pai→filho mesmo em lotes separados
    expect((await b.q('SELECT COUNT(*) n FROM materias')).single['n'], 1);
    expect(r1.retidos, 1);
  });

  test(
    'sessões e log só acrescentam: nunca sobrescrevem registro existente',
    () async {
      await dominio(a, 'ct_flashcard_log', 'l1', {'v': 'A'});
      await dominio(b, 'ct_flashcard_log', 'l1', {'v': 'B'});
      await dominio(b, 'ct_flashcard_log', 'l2', {'v': 'B2'});
      await a.sync();
      await b.sync();
      await a.sync();
      expect(await b.payloadDominio('ct_flashcard_log', 'l1'), contains('"B"'));
      expect(await a.payloadDominio('ct_flashcard_log', 'l1'), contains('"A"'));
      expect(await a.payloadDominio('ct_flashcard_log', 'l2'), isNotNull);
    },
  );

  test(
    'flashcard: conteúdo pelo HLC, estudo (srs) pela revisão mais recente',
    () async {
      await dominio(a, 'ct_flashcards', 'f1', {
        'deckId': 'd',
        'frente': 'v0',
        'srs': {'lastReview': '2026-01-01', 'reviews': 1},
      });
      await dominio(a, 'ct_flashcard_decks', 'd', {'n': 1});
      await a.sync();
      await b.sync();
      // A estuda (revisão nova); B edita o texto depois (HLC maior)
      await dominio(a, 'ct_flashcards', 'f1', {
        'deckId': 'd',
        'frente': 'v0',
        'srs': {'lastReview': '2026-02-10', 'reviews': 5},
      });
      await dominio(b, 'ct_flashcards', 'f1', {
        'deckId': 'd',
        'frente': 'texto novo',
        'srs': {'lastReview': '2026-01-01', 'reviews': 1},
      });
      await a.sync();
      await b.sync();
      await a.sync();
      for (final ap in [a, b]) {
        final p =
            jsonDecode(
                  (await ap.payloadDominio('ct_flashcards', 'f1'))! as String,
                )
                as Map;
        expect(p['frente'], 'texto novo', reason: ap.id);
        expect((p['srs'] as Map)['reviews'], 5, reason: ap.id);
      }
    },
  );

  test('três aparelhos convergem', () async {
    final c = await novoAparelho('ccc', t);
    await concurso(a, 'c1', 'A');
    await concurso(b, 'c2', 'B');
    await concurso(c, 'c3', 'C');
    for (var i = 0; i < 2; i++) {
      await a.sync();
      await b.sync();
      await c.sync();
    }
    for (final ap in [a, b, c]) {
      final ids = (await ap.q(
        'SELECT id FROM concursos ORDER BY id',
      )).map((e) => e['id']).toList();
      expect(ids, ['c1', 'c2', 'c3'], reason: ap.id);
    }
  });

  test('offline longo: vários ciclos acumulados chegam de uma vez', () async {
    for (var i = 0; i < 5; i++) {
      await dominio(a, 'ct_metas', 'm$i', {'i': i});
      await a.sync();
    }
    final r = await b.sync();
    expect(r.lotesBaixados, 5);
    expect(
      (await b.q(
        "SELECT COUNT(*) n FROM domain_records WHERE collection='ct_metas'",
      )).single['n'],
      5,
    );
  });

  test('lote adulterado/corrompido é rejeitado sem tocar o banco', () async {
    await concurso(a, 'c1', 'TRF');
    await a.sync();
    t.lotes['aaa']![1] = Uint8List.fromList([1, 2, 3, 4]);
    await expectLater(b.sync(), throwsA(isA<SyncLoteInvalido>()));
    expect((await b.q('SELECT COUNT(*) n FROM concursos')).single['n'], 0);

    Uint8List lote(Map m) =>
        Uint8List.fromList(GZipEncoder().encode(utf8.encode(jsonEncode(m))));
    final base = {
      'protocolVersion': 1,
      'schemaVersion': 1,
      'deviceId': 'aaa',
      'seq': 1,
    };
    t.lotes['aaa']![1] = lote({
      ...base,
      'ops': [
        {
          'c': 'ct_concursos',
          'id': 'x',
          'hlc': 'lixo',
          'payload': {'id': 'x'},
        },
      ],
    });
    await expectLater(b.sync(), throwsA(isA<SyncLoteInvalido>()));
    t.lotes['aaa']![1] = lote({
      ...base,
      'ops': [
        {
          'c': 'tabela_estranha',
          'id': 'x',
          'hlc': '000000000000001-00000-a',
          'payload': {'id': 'x'},
        },
      ],
    });
    await expectLater(b.sync(), throwsA(isA<SyncLoteInvalido>()));
    t.lotes['aaa']![1] = lote({...base, 'seq': 9, 'ops': []});
    await expectLater(b.sync(), throwsA(isA<SyncLoteInvalido>()));
    t.lotes['aaa']![1] = lote({...base, 'schemaVersion': 99, 'ops': []});
    await expectLater(b.sync(), throwsA(isA<SyncVersaoIncompativel>()));
  });

  test('snapshot: aparelho novo parte dele e depois aplica lotes', () async {
    await concurso(a, 'c1', 'TRF');
    await dominio(a, 'ct_metas', 'm1', {'t': 1});
    await a.sync();
    await dominio(a, 'ct_metas', 'm2', {'t': 2});
    await a.db.delete(
      'domain_records',
      where: 'recordId = ?',
      whereArgs: ['m1'],
    );
    await a.sync();
    await a.engine.publicarSnapshot();
    expect(t.lotes['aaa'], isEmpty);
    await dominio(a, 'ct_metas', 'm3', {'t': 3});
    await a.sync();

    final novo = await novoAparelho('ddd', t);
    await novo.sync();
    expect((await novo.q('SELECT COUNT(*) n FROM concursos')).single['n'], 1);
    expect(await novo.payloadDominio('ct_metas', 'm1'), isNull);
    expect(await novo.payloadDominio('ct_metas', 'm2'), isNotNull);
    expect(await novo.payloadDominio('ct_metas', 'm3'), isNotNull);
  });

  test('divide lotes grandes pelo limite de tamanho', () async {
    final pequeno = SyncEngine(
      store: a.store,
      transport: t,
      deviceId: 'aaa',
      limiteLoteBytes: 300,
    );
    for (var i = 0; i < 10; i++) {
      await dominio(a, 'ct_metas', 'm$i', {'texto': 'x' * 100});
    }
    await pequeno.sincronizar();
    expect(t.lotes['aaa']!.length, greaterThan(1));
    await b.sync();
    expect(
      (await b.q(
        "SELECT COUNT(*) n FROM domain_records WHERE collection='ct_metas'",
      )).single['n'],
      10,
    );
  });

  test('relógio adiantado no futuro não contamina o relógio local', () async {
    final futuro = await novoAparelho(
      'fff',
      t,
      agora: 1800000000000 + 400 * 86400000,
    );
    await dominio(futuro, 'ct_metas', 'm1', {'t': 1});
    await futuro.sync();
    await b.sync();
    int ms(String hlc) => int.parse(hlc.split('-').first);
    // O op do aparelho adiantado é aplicado, mas não puxa o relógio local.
    expect(await b.payloadDominio('ct_metas', 'm1'), isNotNull);
    expect(
      ms(await b.store.configuracao('sync.hlc')),
      lessThan(1800000000000 + 2 * 86400000),
    );
    await dominio(b, 'ct_metas', 'm2', {'t': 2});
    await b.sync();
    expect(
      ms(await b.store.configuracao('sync.hlc')),
      lessThan(1800000000000 + 2 * 86400000),
    );
  });
}

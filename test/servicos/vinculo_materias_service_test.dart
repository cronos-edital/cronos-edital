import 'dart:convert';

import 'package:cronos_edital/db/app_storage.dart';
import 'package:cronos_edital/db/database_helper.dart';
import 'package:cronos_edital/servicos/vinculo_materias_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

late AppStorage _storage;
final _sufixo = DateTime.now().microsecondsSinceEpoch;
String _id(String base) => '${base}_$_sufixo';

Future<List<Map<String, dynamic>>> _ler(String chave) async {
  final bruto = _storage.getString(chave);
  if (bruto == null || bruto.isEmpty) return [];
  return (jsonDecode(bruto) as List)
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();
}

Future<void> _semear({
  required List<Map<String, dynamic>> concursos,
  required List<Map<String, dynamic>> materias,
  List<Map<String, dynamic>> topicos = const [],
  List<Map<String, dynamic>> subtopicos = const [],
  List<Map<String, dynamic>> sessoes = const [],
}) async {
  final cAtual = await _ler('ct_concursos');
  await _storage.setString(
    'ct_concursos',
    jsonEncode([...cAtual, ...concursos]),
  );
  final mAtual = await _ler('ct_materias');
  await _storage.setString('ct_materias', jsonEncode([...mAtual, ...materias]));
  final tAtual = await _ler('ct_topicos');
  await _storage.setString('ct_topicos', jsonEncode([...tAtual, ...topicos]));
  final sAtual = await _ler('ct_subtopicos');
  await _storage.setString(
    'ct_subtopicos',
    jsonEncode([...sAtual, ...subtopicos]),
  );
  final seAtual = await _ler('ct_sessoes');
  await _storage.setString('ct_sessoes', jsonEncode([...seAtual, ...sessoes]));
}

Map<String, dynamic> _topico(
  String id,
  String materiaId,
  String nome, {
  bool estudado = false,
}) => {
  'id': _id(id),
  'materiaId': _id(materiaId),
  'nome': nome,
  'estudado': estudado,
};

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _storage = await AppStorage.getInstance();
  });

  tearDownAll(() async {
    bool meu(Map<String, dynamic> r) =>
        r.values.any((v) => v.toString().contains('_$_sufixo'));
    for (final chave in [
      'ct_sessoes',
      'ct_subtopicos',
      'ct_topicos',
      'ct_materias',
      'ct_concursos',
    ]) {
      final restantes = (await _ler(chave)).where((r) => !meu(r)).toList();
      await _storage.setString(chave, jsonEncode(restantes));
    }
  });

  Future<void> cenario() async {
    await _semear(
      concursos: [
        {'id': _id('cA'), 'nome': 'Edital A', 'banca': 'X'},
        {'id': _id('cB'), 'nome': 'Edital B', 'banca': 'Y'},
        {'id': _id('cC'), 'nome': 'Edital C', 'banca': 'Z'},
      ],
      materias: [
        {'id': _id('mA'), 'concursoId': _id('cA'), 'nome': 'Português'},
        {'id': _id('mB'), 'concursoId': _id('cB'), 'nome': 'Língua Portuguesa'},
        {'id': _id('mC'), 'concursoId': _id('cC'), 'nome': 'Português'},
      ],
      topicos: [
        _topico('tA1', 'mA', 'Crase', estudado: true),
        _topico('tA2', 'mA', 'Pontuação'),
        _topico('tB1', 'mB', 'Crase'),
        _topico('tB2', 'mB', 'Pontuação'),
        _topico('tB3', 'mB', 'Regência verbal'),
      ],
    );
  }

  group('unirMaterias', () {
    test('une sem criar matérias novas e persiste o vinculoId', () async {
      await cenario();
      final antes = (await _ler('ct_materias')).length;

      final vinculoId = await VinculoMateriasService.unirMaterias([
        _id('mA'),
        _id('mB'),
      ]);

      expect(vinculoId, isNotNull);
      final materias = await _ler('ct_materias');
      expect(
        materias.length,
        antes,
        reason: 'vincular não pode duplicar matérias',
      );
      final porId = {for (final m in materias) m['id']: m};
      expect(porId[_id('mA')]!['vinculoId'], vinculoId);
      expect(porId[_id('mB')]!['vinculoId'], vinculoId);
      expect(porId[_id('mC')]!['vinculoId'], isNull);
    });

    test('compartilha o progresso dos tópicos equivalentes', () async {
      final topicos = await _ler('ct_topicos');
      final porId = {for (final t in topicos) t['id']: t};
      expect(
        porId[_id('tB1')]!['estudado'],
        true,
        reason: 'Crase estudada em A',
      );
      expect(porId[_id('tB2')]!['estudado'], false);
      expect(porId[_id('tB3')]!['estudado'], false);
    });

    test('recusa unir duas matérias do mesmo edital', () async {
      await _semear(
        concursos: const [],
        materias: [
          {
            'id': _id('mA2'),
            'concursoId': _id('cA'),
            'nome': 'Português Extra',
          },
        ],
      );
      final r = await VinculoMateriasService.unirMaterias([
        _id('mA'),
        _id('mA2'),
      ]);
      expect(r, isNull);
    });

    test(
      'ligar a terceira matéria reaproveita o vinculoId existente',
      () async {
        final materias = await _ler('ct_materias');
        final existente = materias.firstWhere(
          (m) => m['id'] == _id('mA'),
        )['vinculoId'];
        final r = await VinculoMateriasService.unirMaterias([
          _id('mC'),
          _id('mA'),
        ]);
        expect(r, existente);
        expect(
          (await VinculoMateriasService.idsEquivalentes(_id('mC'))).toSet(),
          {_id('mA'), _id('mB'), _id('mC')},
        );
      },
    );
  });

  group('progresso compartilhado', () {
    test('marcar tópico estudado propaga para os equivalentes', () async {
      await VinculoMateriasService.propagarTopicoEstudado(_id('tB2'), true);
      final topicos = await _ler('ct_topicos');
      final porId = {for (final t in topicos) t['id']: t};
      expect(porId[_id('tA2')]!['estudado'], true);
      expect(porId[_id('tB3')]!['estudado'], false);
    });

    test('desmarcar também propaga', () async {
      await VinculoMateriasService.propagarTopicoEstudado(_id('tA1'), false);
      final topicos = await _ler('ct_topicos');
      final porId = {for (final t in topicos) t['id']: t};
      expect(porId[_id('tB1')]!['estudado'], false);
    });
  });

  group('desfazer e rejeitar', () {
    test('desfazerVinculo remove só a matéria escolhida', () async {
      await VinculoMateriasService.desfazerVinculo(_id('mC'));
      final materias = await _ler('ct_materias');
      final porId = {for (final m in materias) m['id']: m};
      expect(porId[_id('mC')]!['vinculoId'], isNull);
      expect(porId[_id('mA')]!['vinculoId'], isNotNull);
      expect(porId[_id('mB')]!['vinculoId'], porId[_id('mA')]!['vinculoId']);
    });

    test('desfazer deixando uma só matéria dissolve o vínculo', () async {
      await VinculoMateriasService.desfazerVinculo(_id('mB'));
      final materias = await _ler('ct_materias');
      final porId = {for (final m in materias) m['id']: m};
      expect(porId[_id('mA')]!['vinculoId'], isNull);
    });

    test('rejeição de par é persistida e simétrica', () async {
      await VinculoMateriasService.rejeitarPar(_id('mA'), _id('mC'));
      final rej = await VinculoMateriasService.paresRejeitados();
      expect(
        rej,
        contains(VinculoMateriasService.chavePar(_id('mC'), _id('mA'))),
      );
    });
  });

  group('cópias redundantes criadas pelo vínculo antigo', () {
    test('remove cópia _vinc sem uso e preserva progresso', () async {
      await _semear(
        concursos: [
          {'id': _id('cD'), 'nome': 'Edital D', 'banca': 'W'},
        ],
        materias: [
          {'id': _id('mD'), 'concursoId': _id('cD'), 'nome': 'Matemática'},
          {
            'id': '${_id('mDcopia')}_vinc',
            'concursoId': _id('cD'),
            'nome': 'Matemática',
          },
        ],
        topicos: [
          _topico('tD1', 'mD', 'Porcentagem'),
          {
            'id': '${_id('tDc1')}_vinc',
            'materiaId': '${_id('mDcopia')}_vinc',
            'nome': 'Porcentagem',
            'estudado': true,
          },
        ],
      );

      final removidas = await VinculoMateriasService.removerCopiasRedundantes();

      expect(removidas, 1);
      final materias = await _ler('ct_materias');
      expect(materias.any((m) => m['id'] == '${_id('mDcopia')}_vinc'), isFalse);
      expect(materias.any((m) => m['id'] == _id('mD')), isTrue);
      final topicos = await _ler('ct_topicos');
      expect(topicos.any((t) => t['id'] == '${_id('tDc1')}_vinc'), isFalse);
      final mantido = topicos.firstWhere((t) => t['id'] == _id('tD1'));
      expect(mantido['estudado'], true);
    });

    test(
      'cópia com sessões de estudo é unida e o tempo vai para a mantida',
      () async {
        await _semear(
          concursos: const [],
          materias: [
            {
              'id': '${_id('mDusada')}_vinc',
              'concursoId': _id('cD'),
              'nome': 'Matemática',
            },
          ],
          sessoes: [
            {
              'id': _id('sess1'),
              'concursoId': _id('cD'),
              'materiaId': '${_id('mDusada')}_vinc',
              'data': '2026-12-01',
              'duracaoSegundos': 600,
            },
          ],
        );
        final removidas =
            await VinculoMateriasService.removerCopiasRedundantes();
        expect(removidas, 1);
        final materias = await _ler('ct_materias');
        expect(
          materias.any((m) => m['id'] == '${_id('mDusada')}_vinc'),
          isFalse,
        );
        final sessoes = await _ler('ct_sessoes');
        expect(
          sessoes.firstWhere((s) => s['id'] == _id('sess1'))['materiaId'],
          _id('mD'),
        );
      },
    );
  });

  group('mesclar cópias do vínculo antigo (duplicadas em cada edital)', () {
    test(
      'une a cópia à matéria equivalente do mesmo edital sem perder tempo nem progresso',
      () async {
        await _semear(
          concursos: [
            {'id': _id('cE'), 'nome': 'Edital E', 'banca': 'X'},
            {'id': _id('cF'), 'nome': 'Edital F', 'banca': 'Y'},
          ],
          materias: [
            {'id': _id('mE'), 'concursoId': _id('cE'), 'nome': 'Informática'},
            {
              'id': _id('mF'),
              'concursoId': _id('cF'),
              'nome': 'Noções de Informática',
            },
            // Cópias criadas pelo botão antigo, uma em cada edital.
            {
              'id': '${_id('mEc')}_vinc',
              'concursoId': _id('cE'),
              'nome': 'Noções de Informática',
            },
            {
              'id': '${_id('mFc')}_vinc',
              'concursoId': _id('cF'),
              'nome': 'Informática',
            },
          ],
          topicos: [
            _topico('tE1', 'mE', 'Windows'),
            _topico('tE2', 'mE', 'Excel'),
            {
              'id': '${_id('tEc1')}_vinc',
              'materiaId': '${_id('mEc')}_vinc',
              'nome': 'Windows',
              'estudado': true,
            },
            {
              'id': '${_id('tEc3')}_vinc',
              'materiaId': '${_id('mEc')}_vinc',
              'nome': 'Redes',
              'estudado': false,
            },
            _topico('tF1', 'mF', 'Windows'),
            {
              'id': '${_id('tFc1')}_vinc',
              'materiaId': '${_id('mFc')}_vinc',
              'nome': 'Windows',
            },
          ],
          sessoes: [
            {
              'id': _id('sc1'),
              'concursoId': _id('cE'),
              'materiaId': '${_id('mEc')}_vinc',
              'topicoId': '${_id('tEc1')}_vinc',
              'materiaNome': 'Noções de Informática',
              'data': '2026-12-10',
              'duracaoSegundos': 900,
            },
          ],
        );

        final mesclou = await VinculoMateriasService.mesclarCopiasDuplicadas();
        expect(mesclou, 2);

        final materias = await _ler('ct_materias');
        final ids = materias.map((m) => m['id']).toSet();
        expect(ids, isNot(contains('${_id('mEc')}_vinc')));
        expect(ids, isNot(contains('${_id('mFc')}_vinc')));
        expect(ids, containsAll([_id('mE'), _id('mF')]));

        final topicos = await _ler('ct_topicos');
        final porId = {for (final t in topicos) t['id']: t};
        expect(
          porId[_id('tE1')]!['estudado'],
          true,
          reason: 'progresso da cópia preservado',
        );
        expect(porId.containsKey('${_id('tEc1')}_vinc'), isFalse);
        // Tópico que só existia na cópia vira tópico da matéria mantida.
        expect(porId['${_id('tEc3')}_vinc']!['materiaId'], _id('mE'));

        final sessoes = await _ler('ct_sessoes');
        final sessao = sessoes.firstWhere((s) => s['id'] == _id('sc1'));
        expect(sessao['materiaId'], _id('mE'));
        expect(sessao['topicoId'], _id('tE1'));
        expect(sessao['duracaoSegundos'], 900);
      },
    );

    test('é idempotente', () async {
      expect(await VinculoMateriasService.mesclarCopiasDuplicadas(), 0);
    });

    test(
      'mantém cópia sem equivalente no mesmo edital (matéria que o edital não tinha)',
      () async {
        await _semear(
          concursos: const [],
          materias: [
            {
              'id': '${_id('mFsolo')}_vinc',
              'concursoId': _id('cF'),
              'nome': 'Estatística',
              'vinculoId': 'vx_$_sufixo',
            },
          ],
        );
        expect(await VinculoMateriasService.mesclarCopiasDuplicadas(), 0);
        expect(
          (await _ler(
            'ct_materias',
          )).any((m) => m['id'] == '${_id('mFsolo')}_vinc'),
          isTrue,
        );
      },
    );
  });

  group('vincularMateria pela tela do edital não duplica', () {
    test('se o edital já tem a equivalente, une em vez de copiar', () async {
      await _semear(
        concursos: [
          {'id': _id('cG'), 'nome': 'Edital G', 'banca': 'X'},
          {'id': _id('cH'), 'nome': 'Edital H', 'banca': 'Y'},
        ],
        materias: [
          {
            'id': _id('mG'),
            'concursoId': _id('cG'),
            'nome': 'Língua Portuguesa',
          },
          {'id': _id('mH'), 'concursoId': _id('cH'), 'nome': 'Português'},
        ],
      );
      final antes = (await _ler('ct_materias')).length;

      final r = await VinculoMateriasService.vincularMateria(
        materiaOrigemId: _id('mG'),
        concursoDestinoId: _id('cH'),
      );

      expect(r, isNotNull);
      expect(r!['id'], _id('mH'), reason: 'devolve a matéria existente');
      final materias = await _ler('ct_materias');
      expect(materias.length, antes);
      final porId = {for (final m in materias) m['id']: m};
      expect(porId[_id('mG')]!['vinculoId'], isNotNull);
      expect(porId[_id('mH')]!['vinculoId'], porId[_id('mG')]!['vinculoId']);
    });

    test(
      'se o edital não tem a matéria, cria uma única cópia já vinculada',
      () async {
        final antes = (await _ler('ct_materias')).length;
        final r = await VinculoMateriasService.vincularMateria(
          materiaOrigemId: _id('mG'),
          concursoDestinoId: _id('cD'),
        );
        expect(r, isNotNull);
        expect((await _ler('ct_materias')).length, antes + 1);
        expect(r!['vinculoId'], isNotNull);
      },
    );
  });

  test('DatabaseHelper persiste vinculoId na tabela materias', () async {
    final db = await DatabaseHelper.instance.database;
    final colunas = (await db.rawQuery(
      'PRAGMA table_info(materias)',
    )).map((c) => c['name']).toSet();
    expect(colunas, contains('vinculoId'));
  });
}

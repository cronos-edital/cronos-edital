import 'dart:convert';

import 'package:cronos_edital/db/app_storage.dart';
import 'package:cronos_edital/db/database_helper.dart';
import 'package:cronos_edital/servicos/recuperacao_materias_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

late AppStorage _s;

Future<List<Map<String, dynamic>>> _ler(String c) async {
  final b = _s.getString(c);
  if (b == null || b.isEmpty) return [];
  return (jsonDecode(b) as List)
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();
}

Future<void> _gravar(String c, List<Map<String, dynamic>> l) =>
    _s.setString(c, jsonEncode(l));

Map<String, dynamic> _t(String id, String mat, String nome) => {
  'id': id,
  'materiaId': mat,
  'nome': nome,
  'estudado': false,
};

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await databaseFactory.deleteDatabase(inMemoryDatabasePath);
    _s = await AppStorage.getInstance();
    for (final c in [
      'ct_sessoes',
      'ct_subtopicos',
      'ct_topicos',
      'ct_materias',
      'ct_concursos',
    ]) {
      await _gravar(c, []);
    }
  });

  test(
    'recria matérias órfãs no edital vazio de mesmo carimbo de criação',
    () async {
      await _gravar('ct_concursos', [
        {'id': 'concurso_1798236870288', 'nome': 'BNB'},
        {'id': 'concurso_1700000000000', 'nome': 'Outro'},
      ]);
      await _gravar('ct_materias', [
        {
          'id': 'materia_1700000000010_0_1',
          'concursoId': 'concurso_1700000000000',
          'nome': 'Língua Portuguesa',
        },
      ]);
      await _gravar('ct_topicos', [
        _t(
          'topico_1798236870290338_0_1',
          'materia_1798236870290335_0_9',
          'Crase',
        ),
        _t(
          'topico_1798236870290339_1_2',
          'materia_1798236870290335_0_9',
          'Pontuação',
        ),
        _t(
          'topico_1798236870290400_0_3',
          'materia_1798236870290361_1_8',
          'Juros',
        ),
      ]);

      final n = await RecuperacaoMateriasService.recuperarOrfas();
      expect(n, 2);

      final m = await _ler('ct_materias');
      final recuperadas = m
          .where((x) => x['concursoId'] == 'concurso_1798236870288')
          .toList();
      expect(recuperadas.map((x) => x['id']).toSet(), {
        'materia_1798236870290335_0_9',
        'materia_1798236870290361_1_8',
      });
      expect(
        recuperadas.every((x) => (x['nome'] as String).isNotEmpty),
        isTrue,
      );
      // idempotente
      expect(await RecuperacaoMateriasService.recuperarOrfas(), 0);
    },
  );

  test('usa o nome de matéria de outro edital com os mesmos tópicos', () async {
    await _gravar('ct_concursos', [
      {'id': 'concurso_1798236870288', 'nome': 'BNB'},
      {'id': 'concurso_1700000000000', 'nome': 'Outro'},
    ]);
    await _gravar('ct_materias', [
      {
        'id': 'materia_1700000000010_0_1',
        'concursoId': 'concurso_1700000000000',
        'nome': 'Língua Portuguesa',
      },
    ]);
    await _gravar('ct_topicos', [
      _t('topico_1700000000011_0_1', 'materia_1700000000010_0_1', 'Crase'),
      _t('topico_1700000000012_0_2', 'materia_1700000000010_0_1', 'Pontuação'),
      _t(
        'topico_1700000000013_0_3',
        'materia_1700000000010_0_1',
        'Concordância',
      ),
      _t(
        'topico_1798236870290338_0_1',
        'materia_1798236870290335_0_9',
        'Crase',
      ),
      _t(
        'topico_1798236870290339_1_2',
        'materia_1798236870290335_0_9',
        'Pontuação',
      ),
      _t(
        'topico_1798236870290340_1_3',
        'materia_1798236870290335_0_9',
        'Concordância',
      ),
    ]);
    await RecuperacaoMateriasService.recuperarOrfas();
    final m = await _ler('ct_materias');
    final rec = m.firstWhere((x) => x['id'] == 'materia_1798236870290335_0_9');
    expect(rec['nome'], 'Língua Portuguesa');
  });

  test(
    'não mexe em edital que já tem matérias nem em órfãs ambíguas',
    () async {
      await _gravar('ct_concursos', [
        {'id': 'concurso_1798236870288', 'nome': 'BNB'},
      ]);
      await _gravar('ct_materias', [
        {
          'id': 'materia_1798236870290000_0_1',
          'concursoId': 'concurso_1798236870288',
          'nome': 'Direito',
        },
      ]);
      await _gravar('ct_topicos', [
        _t('topico_1_0_1', 'materia_999_0_9', 'Crase'),
      ]);
      expect(await RecuperacaoMateriasService.recuperarOrfas(), 0);
      expect((await _ler('ct_materias')).length, 1);
    },
  );

  test('usa o nome da matéria registrado nas questões', () async {
    final db = await DatabaseHelper.instance.database;
    await db.insert('questoes', {
      'id': 'q1',
      'materia': 'Direito Penal',
      'topico': 'Crime doloso',
      'enunciado': 'x',
      'alternativas': '[]',
      'gabarito': 0,
    });
    await _gravar('ct_concursos', [
      {'id': 'concurso_1798236870288', 'nome': 'BNB'},
    ]);
    await _gravar('ct_topicos', [
      _t(
        'topico_1798236870290338_0_1',
        'materia_1798236870290335_0_9',
        'Crime doloso',
      ),
    ]);
    await RecuperacaoMateriasService.recuperarOrfas();
    final m = await _ler('ct_materias');
    expect(m.single['nome'], 'Direito Penal');
  });
}

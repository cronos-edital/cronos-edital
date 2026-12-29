import 'dart:convert';

import 'package:cronos_edital/db/app_storage.dart';
import 'package:cronos_edital/db/database_helper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Editar um edital regrava `ct_concursos`. Isso NÃO pode apagar as matérias
/// nem as sessões de estudo (as chaves estrangeiras têm ON DELETE CASCADE).
void main() {
  final sufixo = DateTime.now().microsecondsSinceEpoch;
  final cId = 'c_$sufixo';
  final mId = 'm_$sufixo';
  final sId = 's_$sufixo';

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<List<Map<String, Object?>>> linhas(String tabela, String id) async {
    final db = await DatabaseHelper.instance.database;
    return db.query(tabela, where: 'id = ?', whereArgs: [id]);
  }

  test('regravar ct_concursos mantém matérias e sessões no banco', () async {
    final storage = await AppStorage.getInstance();
    final concurso = {'id': cId, 'nome': 'Edital', 'banca': 'X'};
    await storage.setString('ct_concursos', jsonEncode([concurso]));
    await storage.setString(
      'ct_materias',
      jsonEncode([
        {'id': mId, 'concursoId': cId, 'nome': 'Português'},
      ]),
    );
    await storage.setString(
      'ct_sessoes',
      jsonEncode([
        {
          'id': sId,
          'concursoId': cId,
          'materiaId': mId,
          'data': '2026-12-01',
          'duracaoSegundos': 600,
        },
      ]),
    );
    expect(await linhas('materias', mId), hasLength(1));
    expect(await linhas('sessoes', sId), hasLength(1));

    // O que a tela "Editar Edital" faz ao salvar sem adicionar matérias.
    await storage.setString(
      'ct_concursos',
      jsonEncode([
        {...concurso, 'nome': 'Edital editado'},
      ]),
    );

    expect(await linhas('materias', mId), hasLength(1), reason: 'matéria');
    expect(await linhas('sessoes', sId), hasLength(1), reason: 'sessão');
    expect((await linhas('concursos', cId)).single['nome'], 'Edital editado');
  });

  test('regravar ct_materias mantém as sessões de estudo no banco', () async {
    final storage = await AppStorage.getInstance();
    await storage.setString(
      'ct_materias',
      jsonEncode([
        {'id': mId, 'concursoId': cId, 'nome': 'Português', 'vinculoId': 'v1'},
      ]),
    );
    expect(await linhas('sessoes', sId), hasLength(1));
    expect((await linhas('materias', mId)).single['vinculoId'], 'v1');
  });

  test('remover da lista ainda apaga de verdade (e leva as sessões)', () async {
    final storage = await AppStorage.getInstance();
    await storage.setString('ct_materias', jsonEncode(<Object>[]));
    expect(await linhas('materias', mId), isEmpty);
    expect(await linhas('sessoes', sId), isEmpty);
    await storage.setString('ct_concursos', jsonEncode(<Object>[]));
    expect(await linhas('concursos', cId), isEmpty);
  });

  test(
    'atualizar um concurso por inserirConcursoLocal/sincronizar mantém as matérias',
    () async {
      final storage = await AppStorage.getInstance();
      final c2 = 'c2_$sufixo';
      final m2 = 'm2_$sufixo';
      await storage.setString(
        'ct_concursos',
        jsonEncode([
          {'id': c2, 'nome': 'Edital 2', 'banca': 'X'},
        ]),
      );
      await storage.setString(
        'ct_materias',
        jsonEncode([
          {'id': m2, 'concursoId': c2, 'nome': 'Matemática'},
        ]),
      );

      await DatabaseHelper.instance.inserirConcursoLocal({
        'id': c2,
        'nome': 'Editado',
        'banca': 'X',
      });
      await DatabaseHelper.instance.sincronizarConcursos([
        {'id': c2, 'nome': 'Editado 2', 'banca': 'X'},
      ]);

      expect(await linhas('materias', m2), hasLength(1));
      expect((await linhas('concursos', c2)).single['nome'], 'Editado 2');
    },
  );
}

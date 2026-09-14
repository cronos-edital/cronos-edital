import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/db/database_helper.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test(
    'SQLite mantém foreign_keys ativado e rejeita matéria sem concurso',
    () async {
      final db = await DatabaseHelper.instance.database;
      final pragma = await db.rawQuery('PRAGMA foreign_keys');
      expect(pragma.single.values.single, 1);

      expect(
        () => DatabaseHelper.instance.inserirMateriaLocal({
          'id': 'materia-invalida-${DateTime.now().microsecondsSinceEpoch}',
          'concursoId': 'concurso-inexistente',
          'nome': 'Inválida',
        }),
        throwsA(isA<DatabaseException>()),
      );
    },
  );

  test('diagnóstico identifica e reparo remove referências órfãs', () async {
    final db = await DatabaseHelper.instance.database;
    final id = 'concurso-orfo-${DateTime.now().microsecondsSinceEpoch}';

    await db.execute('PRAGMA foreign_keys = OFF');
    await db.insert('materias', {
      'id': 'materia-orfa-$id',
      'concursoId': id,
      'nome': 'Órfã',
    });
    await db.execute('PRAGMA foreign_keys = ON');

    final antes = await DatabaseHelper.instance.diagnosticarRegistrosOrfaos();
    expect(antes['materias_sem_concurso'], greaterThanOrEqualTo(1));

    final removidos = await DatabaseHelper.instance.repararRegistrosOrfaos();
    expect(removidos['materias_sem_concurso'], greaterThanOrEqualTo(1));

    final depois = await DatabaseHelper.instance.diagnosticarRegistrosOrfaos();
    expect(depois['materias_sem_concurso'], 0);
  });

  test('excluir concurso remove matérias e sessões por cascata', () async {
    final id = 'concurso-cascade-${DateTime.now().microsecondsSinceEpoch}';
    final materiaId =
        'materia-cascade-${DateTime.now().microsecondsSinceEpoch}';
    final sessaoId = 'sessao-cascade-${DateTime.now().microsecondsSinceEpoch}';

    await DatabaseHelper.instance.substituirConcursoComMaterias(
      {'id': id, 'nome': 'Cascade', 'banca': 'Teste'},
      [
        {'id': materiaId, 'concursoId': id, 'nome': 'Matéria'},
      ],
    );
    await DatabaseHelper.instance.inserirSessao({
      'id': sessaoId,
      'concursoId': id,
      'materiaId': materiaId,
      'duracaoSegundos': 1,
    });

    await DatabaseHelper.instance.excluirConcursoLocal(id, [materiaId]);

    expect(
      (await DatabaseHelper.instance.getConcursos()).any((e) => e['id'] == id),
      isFalse,
    );
    expect((await DatabaseHelper.instance.getMateriasPorConcurso(id)), isEmpty);
    expect(
      (await DatabaseHelper.instance.getSessoes()).any(
        (e) => e['id'] == sessaoId,
      ),
      isFalse,
    );
  });
}

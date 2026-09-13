import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/db/database_helper.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test(
    'sincronização incremental preserva ausentes e rejeita versão antiga',
    () async {
      final idA = 'sync-a-${DateTime.now().microsecondsSinceEpoch}';
      final idB = 'sync-b-${DateTime.now().microsecondsSinceEpoch}';

      await DatabaseHelper.instance.sincronizarConcursos([
        {'id': idA, 'nome': 'Original A', 'updatedAt': '2026-09-11T10:00:00Z'},
        {'id': idB, 'nome': 'Original B', 'updatedAt': '2026-09-11T10:00:00Z'},
      ]);
      await DatabaseHelper.instance.sincronizarConcursos([
        {
          'id': idA,
          'nome': 'Atualizado A',
          'updatedAt': '2026-09-11T11:00:00Z',
        },
      ]);

      var concursos = await DatabaseHelper.instance.getConcursos();
      var porId = {for (final concurso in concursos) concurso['id']: concurso};
      expect(porId[idA]?['nome'], 'Atualizado A');
      expect(porId[idB]?['nome'], 'Original B');

      await DatabaseHelper.instance.sincronizarConcursos([
        {
          'id': idA,
          'nome': 'Versão antiga',
          'updatedAt': '2026-09-11T09:00:00Z',
        },
      ]);

      concursos = await DatabaseHelper.instance.getConcursos();
      porId = {for (final concurso in concursos) concurso['id']: concurso};
      expect(porId[idA]?['nome'], 'Atualizado A');
    },
  );

  test('substituição local remove registros ausentes do snapshot', () async {
    final idA = 'local-a-${DateTime.now().microsecondsSinceEpoch}';
    final idB = 'local-b-${DateTime.now().microsecondsSinceEpoch}';

    await DatabaseHelper.instance.substituirConcursosLocais([
      {'id': idA, 'nome': 'A'},
      {'id': idB, 'nome': 'B'},
    ]);
    await DatabaseHelper.instance.substituirConcursosLocais([
      {'id': idA, 'nome': 'A atualizado'},
    ]);

    final concursos = await DatabaseHelper.instance.getConcursos();
    final ids = concursos.map((concurso) => concurso['id']).toSet();
    expect(ids, {idA});
    expect(concursos.single['nome'], 'A atualizado');
  });
}

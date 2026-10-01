import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/db/database_helper.dart';

/// Regressão para a otimização de `substituirColecaoDominios` (ponto de
/// melhoria 3 da análise): antes, toda escrita numa coleção de domínio
/// apagava e reinseria TODAS as linhas no SQLite. Agora só grava o que
/// realmente mudou. Estes testes provam que:
///   1) o resultado final continua correto (comportamento preservado);
///   2) um registro que não mudou não é reescrito (a otimização acontece
///      de verdade, não só "não quebra nada").
void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  const colecao = 'ct_teste_diff';

  Future<int?> rowidDe(String recordId) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.rawQuery(
      'SELECT rowid AS rid FROM domain_records WHERE collection = ? AND recordId = ?',
      [colecao, recordId],
    );
    return rows.isEmpty ? null : rows.first['rid'] as int?;
  }

  test('grava e lê de volta a coleção inteira corretamente', () async {
    await DatabaseHelper.instance.substituirColecaoDominios(colecao, [
      {'id': '1', 'nome': 'A'},
      {'id': '2', 'nome': 'B'},
      {'id': '3', 'nome': 'C'},
    ]);

    final lidos = await DatabaseHelper.instance.lerColecaoDominios(colecao);
    expect(lidos, [
      {'id': '1', 'nome': 'A'},
      {'id': '2', 'nome': 'B'},
      {'id': '3', 'nome': 'C'},
    ]);
  });

  test(
    'adicionar 1 registro no fim não reescreve os registros existentes',
    () async {
      await DatabaseHelper.instance.substituirColecaoDominios(colecao, [
        {'id': '1', 'nome': 'A'},
        {'id': '2', 'nome': 'B'},
        {'id': '3', 'nome': 'C'},
      ]);
      final rowidAntes = await rowidDe('1');
      expect(rowidAntes, isNotNull);

      await DatabaseHelper.instance.substituirColecaoDominios(colecao, [
        {'id': '1', 'nome': 'A'},
        {'id': '2', 'nome': 'B'},
        {'id': '3', 'nome': 'C'},
        {'id': '4', 'nome': 'D'},
      ]);

      final lidos = await DatabaseHelper.instance.lerColecaoDominios(colecao);
      expect(lidos, [
        {'id': '1', 'nome': 'A'},
        {'id': '2', 'nome': 'B'},
        {'id': '3', 'nome': 'C'},
        {'id': '4', 'nome': 'D'},
      ]);

      final rowidDepois = await rowidDe('1');
      expect(
        rowidDepois,
        rowidAntes,
        reason:
            'registro sem mudança não deveria ser regravado (rowid muda quando uma linha é reinserida)',
      );
    },
  );

  test('remover 1 registro do meio mantém os outros intactos', () async {
    await DatabaseHelper.instance.substituirColecaoDominios(colecao, [
      {'id': '1', 'nome': 'A'},
      {'id': '2', 'nome': 'B'},
      {'id': '3', 'nome': 'C'},
    ]);

    await DatabaseHelper.instance.substituirColecaoDominios(colecao, [
      {'id': '1', 'nome': 'A'},
      {'id': '3', 'nome': 'C'},
    ]);

    final lidos = await DatabaseHelper.instance.lerColecaoDominios(colecao);
    expect(lidos, [
      {'id': '1', 'nome': 'A'},
      {'id': '3', 'nome': 'C'},
    ]);
  });

  test('regravar a mesma lista sem mudanças é idempotente', () async {
    final lista = [
      {'id': '1', 'nome': 'A'},
      {'id': '2', 'nome': 'B'},
    ];
    await DatabaseHelper.instance.substituirColecaoDominios(colecao, lista);
    await DatabaseHelper.instance.substituirColecaoDominios(colecao, lista);

    final lidos = await DatabaseHelper.instance.lerColecaoDominios(colecao);
    expect(lidos, lista);
  });

  test('lê uma página ordenada sem carregar a coleção inteira', () async {
    await DatabaseHelper.instance.substituirColecaoDominios(colecao, [
      for (var index = 0; index < 7; index++) {'id': '$index', 'ordem': index},
    ]);

    final pagina = await DatabaseHelper.instance.lerPaginaColecaoDominios(
      colecao,
      limite: 3,
      deslocamento: 3,
    );

    expect(pagina, [
      {'id': '3', 'ordem': 3},
      {'id': '4', 'ordem': 4},
      {'id': '5', 'ordem': 5},
    ]);
  });

  test('rejeita parâmetros de paginação inválidos', () async {
    expect(
      () =>
          DatabaseHelper.instance.lerPaginaColecaoDominios(colecao, limite: 0),
      throwsArgumentError,
    );
    expect(
      () => DatabaseHelper.instance.lerPaginaColecaoDominios(
        colecao,
        limite: 1,
        deslocamento: -1,
      ),
      throwsArgumentError,
    );
  });
}

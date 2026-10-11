import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/db/app_storage.dart';
import 'package:tracker_editais/db/database_helper.dart';
import 'package:tracker_editais/servicos/limpeza_duplicados_service.dart';

/// Issues #23 e #24.
///
/// #24: a tela de editais premium só precisa saber QUAIS ids já estão
/// instalados, não a linha completa de cada concurso. Os dois primeiros
/// testes provam que getConcursosIds() devolve exatamente os ids.
///
/// #23: a chamada de LimpezaDuplicadosService deixou de bloquear a
/// primeira renderização da tela, mas a migração em si não foi alterada.
/// O terceiro teste prova que o efeito da migração — remover concursos
/// premium duplicados — continua intacto quando chamada de forma
/// independente, sem depender da tela.
///
/// Os três testes compartilham este arquivo (em vez de arquivos separados)
/// para não multiplicar processos concorrentes escrevendo no mesmo arquivo
/// SQLite real usado por DatabaseHelper.instance nos testes deste repositório.
void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test(
    'getConcursosIds devolve só os ids dos concursos salvos localmente',
    () async {
      final idA =
          'concurso-ids-teste-a-${DateTime.now().microsecondsSinceEpoch}';
      final idB =
          'concurso-ids-teste-b-${DateTime.now().microsecondsSinceEpoch}';

      await DatabaseHelper.instance.substituirConcursoComMaterias({
        'id': idA,
        'nome': 'Concurso A',
        'banca': 'Banca A',
      }, const []);
      await DatabaseHelper.instance.substituirConcursoComMaterias({
        'id': idB,
        'nome': 'Concurso B',
        'banca': 'Banca B',
      }, const []);

      final ids = await DatabaseHelper.instance.getConcursosIds();

      expect(ids.contains(idA), isTrue);
      expect(ids.contains(idB), isTrue);
      expect(ids, isA<Set<String>>());

      await DatabaseHelper.instance.excluirConcursoLocal(idA, const []);
      await DatabaseHelper.instance.excluirConcursoLocal(idB, const []);
    },
  );

  test(
    'getConcursosIds reflete remoção: id excluído deixa de aparecer',
    () async {
      final id =
          'concurso-ids-remocao-${DateTime.now().microsecondsSinceEpoch}';

      await DatabaseHelper.instance.substituirConcursoComMaterias({
        'id': id,
        'nome': 'Concurso removível',
        'banca': 'Banca',
      }, const []);
      expect(
        (await DatabaseHelper.instance.getConcursosIds()).contains(id),
        isTrue,
      );

      await DatabaseHelper.instance.excluirConcursoLocal(id, const []);

      expect(
        (await DatabaseHelper.instance.getConcursosIds()).contains(id),
        isFalse,
      );
    },
  );

  test('LimpezaDuplicadosService.executar remove concurso premium duplicado '
      'e mantém o mais recente', () async {
    final sufixo = DateTime.now().microsecondsSinceEpoch;
    final idAntigo = 'dup-$sufixo-antigo';
    final idRecente = 'dup-$sufixo-recente';

    await DatabaseHelper.instance.inserirConcursoLocal({
      'id': idAntigo,
      'nome': 'Concurso Duplicado Teste',
      'banca': 'Banca X',
      'cargo': 'Cargo Y',
      'origem': 'premium',
      'criadoEm': '2026-01-01T00:00:00.000Z',
    });
    await DatabaseHelper.instance.inserirConcursoLocal({
      'id': idRecente,
      'nome': 'Concurso Duplicado Teste',
      'banca': 'Banca X',
      'cargo': 'Cargo Y',
      'origem': 'premium',
      'criadoEm': '2026-02-01T00:00:00.000Z',
    });

    // AppStorage faz cache de ct_concursos a partir do SQLite na primeira
    // inicialização: os dois duplicados precisam já estar salvos antes
    // dessa primeira chamada para a migração conseguir vê-los.
    await AppStorage.getInstance();

    final removidosDoSqlite = <String>[];
    final removidos = await LimpezaDuplicadosService.executar(
      removerDoSqlite: (id, materiaIds) async {
        removidosDoSqlite.add(id);
        await DatabaseHelper.instance.excluirConcursoLocal(id, materiaIds);
      },
    );

    expect(removidos, 1);
    expect(removidosDoSqlite, [idAntigo]);

    final idsRestantes = await DatabaseHelper.instance.getConcursosIds();
    expect(idsRestantes.contains(idAntigo), isFalse);
    expect(idsRestantes.contains(idRecente), isTrue);
  });
}

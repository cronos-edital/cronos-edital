import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/db/database_helper.dart';
import 'package:tracker_editais/modelos/questao.dart';
import 'package:tracker_editais/servicos/banco_questoes_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  late BancoQuestoesService servico;

  setUp(() async {
    servico = BancoQuestoesService();
    final db = await DatabaseHelper.instance.database;
    await db.delete('questoes');
    await db.delete('cadernos');
  });

  Questao questaoDeExemplo({
    String id = 'q1',
    String banca = 'CESPE',
    String ano = '2024',
    String concurso = 'TJPI',
    String materia = 'Direito',
    String topico = 'Licitações',
  }) => Questao(
    id: id,
    banca: banca,
    ano: ano,
    concurso: concurso,
    materia: materia,
    topico: topico,
    enunciado: 'Enunciado de teste',
    alternativas: const ['A', 'B', 'C'],
    gabarito: 0,
  );

  group('BancoQuestoesService', () {
    test('adicionar e listar sem filtro retorna tudo', () async {
      await servico.adicionarQuestao(questaoDeExemplo(id: 'q1'));
      await servico.adicionarQuestao(questaoDeExemplo(id: 'q2'));

      final questoes = await servico.listarQuestoes();
      expect(questoes.length, 2);
    });

    test('filtro por banca restringe a listagem', () async {
      await servico.adicionarQuestao(
        questaoDeExemplo(id: 'q1', banca: 'CESPE'),
      );
      await servico.adicionarQuestao(questaoDeExemplo(id: 'q2', banca: 'FCC'));

      final doCespe = await servico.listarQuestoes(
        filtro: const FiltroQuestoes(banca: 'CESPE'),
      );
      expect(doCespe.length, 1);
      expect(doCespe.single.id, 'q1');
    });

    test('filtro combinando banca+matéria exige os dois', () async {
      await servico.adicionarQuestao(
        questaoDeExemplo(id: 'q1', banca: 'CESPE', materia: 'Direito'),
      );
      await servico.adicionarQuestao(
        questaoDeExemplo(id: 'q2', banca: 'CESPE', materia: 'Português'),
      );

      final filtradas = await servico.listarQuestoes(
        filtro: const FiltroQuestoes(banca: 'CESPE', materia: 'Direito'),
      );
      expect(filtradas.length, 1);
      expect(filtradas.single.id, 'q1');
    });

    test('excluirQuestao remove do banco', () async {
      await servico.adicionarQuestao(questaoDeExemplo(id: 'q1'));
      await servico.excluirQuestao('q1');
      expect(await servico.listarQuestoes(), isEmpty);
    });

    test('valoresDistintos lista bancas sem repetir', () async {
      await servico.adicionarQuestao(
        questaoDeExemplo(id: 'q1', banca: 'CESPE'),
      );
      await servico.adicionarQuestao(
        questaoDeExemplo(id: 'q2', banca: 'CESPE'),
      );
      await servico.adicionarQuestao(questaoDeExemplo(id: 'q3', banca: 'FCC'));

      final bancas = await servico.valoresDistintos('banca');
      expect(bancas.toSet(), {'CESPE', 'FCC'});
    });

    test('valoresDistintos recusa coluna fora da allowlist', () {
      expect(
        () => servico.valoresDistintos('enunciado'),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('salvar, listar e excluir caderno', () async {
      await servico.salvarCaderno(
        'Direito pra TJ',
        const FiltroQuestoes(banca: 'CESPE', materia: 'Direito'),
      );

      final cadernos = await servico.listarCadernos();
      expect(cadernos.length, 1);
      expect(cadernos.single.nome, 'Direito pra TJ');
      expect(cadernos.single.filtro.banca, 'CESPE');

      await servico.excluirCaderno(cadernos.single.id);
      expect(await servico.listarCadernos(), isEmpty);
    });
  });
}

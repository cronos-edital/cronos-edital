import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/db/database_helper.dart';
import 'package:tracker_editais/servicos/licenca_service.dart';
import 'package:tracker_editais/servicos/estatisticas_concursos_service.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('o app considera as identidades antigas e novas como a mesma instalação', () {
    expect(LicencaService.tiposDePacoteCompativeis('com.editaispro.app'), isTrue);
    expect(LicencaService.tiposDePacoteCompativeis('com.example.tracker_editais'), isTrue);
    expect(LicencaService.tiposDePacoteCompativeis('com.trackconcursos.app'), isTrue);
    expect(LicencaService.tiposDePacoteCompativeis('com.outra.app'), isFalse);
  });

  test('o rebrand do app preserva o mesmo fingerprint de dispositivo', () {
    final aliases = LicencaService.pacotesCompativeisParaDispositivo('com.trackconcursos.app');
    expect(aliases, contains('com.trackconcursos.app'));
    expect(aliases, contains('com.editaispro.app'));
    expect(aliases, contains('com.example.tracker_editais'));
    expect(aliases, isNotEmpty);
  });

  test('o banco preserva o nome legado quando existe para não perder concursos instalados', () async {
    final nomeBanco = await DatabaseHelper.resolverNomeBancoParaCompatibilidade();
    expect(nomeBanco, isNotEmpty);
    expect(nomeBanco == 'track_concursos.db' || nomeBanco == 'editais_pro.db', isTrue);
  });

  test('coleções de domínio são persistidas no SQLite em uma operação atômica', () async {
    await DatabaseHelper.instance.substituirColecaoDominios('ct_teste_migracao', [
      {'id': '1', 'nome': 'Primeiro'},
      {'id': '2', 'nome': 'Segundo'},
    ]);

    final registros = await DatabaseHelper.instance.lerColecaoDominios('ct_teste_migracao');

    expect(registros, [
      {'id': '1', 'nome': 'Primeiro'},
      {'id': '2', 'nome': 'Segundo'},
    ]);
  });

  test('o código da licença permanece persistido no SQLite', () async {
    await DatabaseHelper.instance.salvarConfiguracao('ct_teste_licenca', 'codigo-persistido');

    expect(
      await DatabaseHelper.instance.lerConfiguracao('ct_teste_licenca'),
      'codigo-persistido',
    );

    await DatabaseHelper.instance.removerConfiguracao('ct_teste_licenca');
  });

  test('importação premium grava concurso e matérias na mesma transação', () async {
    final concursoId = 'premium-teste-${DateTime.now().microsecondsSinceEpoch}';
    final materiaId = 'materia-premium-teste-${DateTime.now().microsecondsSinceEpoch}';
    await DatabaseHelper.instance.substituirConcursoComMaterias(
      {'id': concursoId, 'nome': 'Concurso Premium', 'banca': 'Banca'},
      [
        {'id': materiaId, 'concursoId': concursoId, 'nome': 'Direito'},
      ],
    );

    final concursos = await DatabaseHelper.instance.getConcursos();
    final materias = await DatabaseHelper.instance.getMateriasPorConcurso(concursoId);

    expect(concursos.any((item) => item['id'] == concursoId), isTrue);
    expect(materias, hasLength(1));
    expect(materias.single['nome'], 'Direito');

    await DatabaseHelper.instance.excluirConcursoLocal(concursoId, [materiaId]);
  });

  test('serviço de estatísticas separa totais gerais por concurso', () async {
    final concursoId = 'estatisticas-teste-${DateTime.now().microsecondsSinceEpoch}';
    await DatabaseHelper.instance.inserirConcursoLocal({'id': concursoId, 'nome': 'Estatísticas', 'banca': 'Banca'});
    await DatabaseHelper.instance.inserirSessao({
      'id': 'sessao-estatisticas-${DateTime.now().microsecondsSinceEpoch}',
      'concursoId': concursoId,
      'data': '2026-09-04',
      'duracaoSegundos': 120,
    });

    final concursos = [
      {'id': concursoId, 'contarEstatisticas': true},
    ];
    final resultado = await const EstatisticasConcursosService().calcular(
      concursos: concursos,
      materias: const [],
      questoes: const [],
    );

    expect(resultado.segundosGerais, 120);
    expect(concursos.single['_segundosCalculados'], 120);

    await DatabaseHelper.instance.excluirConcursoLocal(concursoId, const []);
  });
}

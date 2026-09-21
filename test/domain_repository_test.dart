import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/domain/repositories/domain_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    final databaseDirectory = Directory.systemTemp.createTempSync(
      'tracker_editais_domain_repository_',
    );
    await databaseFactory.setDatabasesPath(databaseDirectory.path);
  });

  test('DomainRepository lê, valida e persiste entidades tipadas', () async {
    SharedPreferences.setMockInitialValues({
      'ct_concursos': jsonEncode([
        {'id': 'c1', 'nome': 'Concurso 1', 'contarEstatisticas': true},
      ]),
      'ct_materias': jsonEncode([
        {'id': 'm1', 'concursoId': 'c1', 'nome': 'Português'},
      ]),
      'ct_sessoes': jsonEncode([
        {
          'id': 's1',
          'concursoId': 'c1',
          'materiaId': 'm1',
          'data': '2026-09-21',
          'duracaoSegundos': 1800,
        },
      ]),
      'ct_topicos': jsonEncode([
        {'id': 't1', 'materiaId': 'm1', 'nome': 'Sintaxe', 'estudado': false},
      ]),
      'ct_subtopicos': jsonEncode([
        {
          'id': 'st1',
          'topicoId': 't1',
          'nome': 'Concordância',
          'estudado': false,
        },
      ]),
      'ct_questoes': jsonEncode([
        {
          'id': 'q1',
          'concursoId': 'c1',
          'materiaId': 'm1',
          'topicoId': 't1',
          'resolvidas': 10,
          'acertos': 8,
        },
      ]),
      'ct_simulados': jsonEncode([
        {
          'id': 'sim1',
          'concursoId': 'c1',
          'nome': 'Simulado 1',
          'criadoEm': '2026-09-20',
          'pct': 80,
          'notasMaterias': {'m1': 75},
        },
      ]),
    });

    final repository = await DomainRepository.create();

    final concursos = await repository.listarConcursos();
    final materias = await repository.listarMaterias();
    final sessoes = await repository.listarSessoes();
    final topicos = await repository.listarTopicos();
    final subtopicos = await repository.listarSubtopicos();
    final questoes = await repository.listarQuestoes();
    final simulados = await repository.listarSimulados();

    expect(concursos.single.id, 'c1');
    expect(materias.single.concursoId, 'c1');
    expect(sessoes.single.duracaoSegundos, 1800);
    expect(topicos.single.nome, 'Sintaxe');
    expect(subtopicos.single.topicoId, 't1');
    expect(questoes.single.acertos, 8);
    expect(simulados.single.notaGeral, 80);

    expect(await repository.atualizarTopicoEstudado('t1', true), isTrue);
    expect((await repository.listarTopicos()).single.estudado, isTrue);

    expect(await repository.atualizarSubtopicoEstudado('st1', true), isTrue);
    expect((await repository.listarSubtopicos()).single.estudado, isTrue);

    final concursoAtualizado = await repository.atualizarContarEstatisticas(
      concursoId: 'c1',
      valor: false,
    );
    expect(concursoAtualizado?.contarEstatisticas, isFalse);
    expect(
      (await repository.listarConcursos()).single.contarEstatisticas,
      isFalse,
    );

    final simuladoAtualizado = simulados.single.copyWith(notaGeral: 92);
    await repository.salvarSimulados([simuladoAtualizado]);
    expect((await repository.listarSimulados()).single.notaGeral, 92);
  });
}

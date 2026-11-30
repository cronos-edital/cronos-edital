import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/domain/models/materia.dart';
import 'package:tracker_editais/domain/models/simulado.dart';
import 'package:tracker_editais/modelos/questao.dart';
import 'package:tracker_editais/servicos/simulado_cronometrado.dart';

Questao q(
  String id,
  String materia, {
  String banca = 'FGV',
  int gabarito = 0,
}) => Questao(
  id: id,
  banca: banca,
  materia: materia,
  enunciado: 'Enunciado $id',
  alternativas: const ['A', 'B', 'C'],
  gabarito: gabarito,
);

void main() {
  const portugues = Materia(
    id: 'm-pt',
    concursoId: 'c1',
    nome: 'Língua Portuguesa',
    ordem: 1,
  );
  const direito = Materia(
    id: 'm-dir',
    concursoId: 'c1',
    nome: 'Direito Constitucional',
    ordem: 2,
  );

  final banco = [
    for (var i = 0; i < 5; i++) q('pt$i', 'lingua portuguesa '),
    for (var i = 0; i < 3; i++) q('dir$i', 'Direito Constitucional'),
    q('dir-cespe', 'Direito Constitucional', banca: 'CEBRASPE'),
    q('outra', 'Informática'),
  ];

  group('montarSimulado', () {
    test('respeita a distribuição por matéria e a ordem do concurso', () {
      final montagem = montarSimulado(
        banco: banco,
        materias: const [direito, portugues],
        quantidades: const {'m-pt': 4, 'm-dir': 2},
        random: Random(1),
      );

      expect(montagem.completa, isTrue);
      expect(montagem.questoes.map((e) => e.materiaId).toList(), [
        'm-pt', 'm-pt', 'm-pt', 'm-pt', 'm-dir', 'm-dir', //
      ]);
      expect(montagem.questoes.map((e) => e.questao.id).toSet(), hasLength(6));
      expect(
        montagem.questoes
            .where((e) => e.materiaId == 'm-pt')
            .every((e) => e.questao.id.startsWith('pt')),
        isTrue,
      );
    });

    test('filtra pela banca e informa o que falta', () {
      final montagem = montarSimulado(
        banco: banco,
        materias: const [portugues, direito],
        quantidades: const {'m-pt': 1, 'm-dir': 2},
        banca: 'cebraspe',
        random: Random(1),
      );

      expect(montagem.completa, isFalse);
      expect(montagem.faltando, {'m-pt': 1, 'm-dir': 1});
      expect(montagem.questoes.single.questao.id, 'dir-cespe');
    });

    test('quantidade zero não inclui a matéria', () {
      final montagem = montarSimulado(
        banco: banco,
        materias: const [portugues, direito],
        quantidades: const {'m-pt': 0, 'm-dir': 1},
      );

      expect(montagem.questoes.single.materiaId, 'm-dir');
    });

    test('conta as questões disponíveis com o mesmo critério', () {
      expect(
        questoesDisponiveis(banco: banco, materias: const [portugues, direito]),
        {'m-pt': 5, 'm-dir': 4},
      );
      expect(
        questoesDisponiveis(
          banco: banco,
          materias: const [portugues, direito],
          banca: 'FGV',
        ),
        {'m-pt': 5, 'm-dir': 3},
      );
    });
  });

  test('corrige por matéria e grava um Simulado legível pelo dashboard', () {
    final questoes = [
      QuestaoSimulado(questao: q('a', 'x', gabarito: 0), materiaId: 'm-pt'),
      QuestaoSimulado(questao: q('b', 'x', gabarito: 1), materiaId: 'm-pt'),
      QuestaoSimulado(questao: q('c', 'x', gabarito: 2), materiaId: 'm-dir'),
    ];

    final correcao = corrigirSimulado(questoes, const {0: 0, 1: 2});

    expect(correcao.acertos, 1);
    expect(correcao.total, 3);
    expect(correcao.notaGeral, 33.3);
    expect(correcao.notasPorMateria, {'m-pt': 50.0, 'm-dir': 0.0});

    final simulado = simuladoDaCorrecao(
      id: 'sim1',
      concursoId: 'c1',
      nome: 'Cronometrado',
      data: DateTime(2026, 11, 9),
      correcao: correcao,
      duracao: const Duration(minutes: 60),
      tempoUsado: const Duration(minutes: 42),
      banca: 'FGV',
    );
    final relido = Simulado.fromJson(simulado.toJson());

    expect(relido.notaGeral, 33.3);
    expect(relido.notasPorMateria, {'m-pt': 50.0, 'm-dir': 0.0});
    expect(relido.extras['origem'], 'cronometrado');
    expect(relido.observacoes, '1 de 3 questões em 42 de 60 min (FGV)');
  });

  test('normaliza acento, caixa e espaços', () {
    expect(normalizarMateria('  Língua   PORTUGUESA '), 'lingua portuguesa');
  });
}

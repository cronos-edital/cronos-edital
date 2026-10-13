import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/domain/models/materia.dart';
import 'package:tracker_editais/domain/models/questao.dart';
import 'package:tracker_editais/servicos/ciclo_estudos_service.dart';

Materia _materia(String id, String nome) =>
    Materia(id: id, concursoId: 'concurso-1', nome: nome);

Questao _questao(String materiaId, int resolvidas, int acertos) => Questao(
  id: 'q-$materiaId-${resolvidas}_$acertos',
  materiaId: materiaId,
  resolvidas: resolvidas,
  acertos: acertos,
);

void main() {
  group('CicloEstudosService.gerar', () {
    test('retorna vazio sem matérias', () {
      final ciclo = CicloEstudosService.gerar(
        materias: const [],
        questoes: const [],
        minutosDisponiveisPorDia: 120,
      );

      expect(ciclo, isEmpty);
    });

    test('retorna vazio quando minutos disponíveis não é positivo', () {
      final ciclo = CicloEstudosService.gerar(
        materias: [_materia('m1', 'Português')],
        questoes: const [],
        minutosDisponiveisPorDia: 0,
      );

      expect(ciclo, isEmpty);
    });

    test(
      'sem dados de questões, distribui o tempo igualmente entre matérias',
      () {
        final ciclo = CicloEstudosService.gerar(
          materias: [_materia('m1', 'Português'), _materia('m2', 'Direito')],
          questoes: const [],
          minutosDisponiveisPorDia: 100,
        );

        expect(ciclo, hasLength(2));
        final total = ciclo.fold<int>(0, (soma, b) => soma + b.minutos);
        expect(
          total,
          100,
          reason: 'soma dos blocos deve bater com o total disponível',
        );
        // Pesos iguais (sem dados) -> minutos aproximadamente iguais.
        expect((ciclo[0].minutos - ciclo[1].minutos).abs() <= 1, isTrue);
      },
    );

    test(
      'matéria com desempenho pior em questões recebe mais tempo no ciclo',
      () {
        final ciclo = CicloEstudosService.gerar(
          materias: [
            _materia('fraca', 'Raciocínio Lógico'),
            _materia('forte', 'Português'),
          ],
          questoes: [
            // 20% de acerto: desempenho fraco.
            _questao('fraca', 10, 2),
            // 90% de acerto: desempenho forte.
            _questao('forte', 10, 9),
          ],
          minutosDisponiveisPorDia: 100,
        );

        final minutosFraca = ciclo
            .firstWhere((b) => b.materiaId == 'fraca')
            .minutos;
        final minutosForte = ciclo
            .firstWhere((b) => b.materiaId == 'forte')
            .minutos;

        expect(minutosFraca, greaterThan(minutosForte));
      },
    );

    test('soma dos minutos dos blocos nunca excede o total disponível', () {
      final ciclo = CicloEstudosService.gerar(
        materias: [
          _materia('m1', 'Português'),
          _materia('m2', 'Matemática'),
          _materia('m3', 'Direito Constitucional'),
          _materia('m4', 'Direito Administrativo'),
          _materia('m5', 'Informática'),
        ],
        questoes: [
          _questao('m1', 7, 5),
          _questao('m2', 7, 1),
          _questao('m3', 7, 6),
          // m4 e m5 sem dados.
        ],
        minutosDisponiveisPorDia: 97, // número que não divide igualmente
      );

      final total = ciclo.fold<int>(0, (soma, b) => soma + b.minutos);
      expect(total, 97);
    });

    test('é determinístico: mesma entrada produz mesma distribuição', () {
      final materias = [_materia('m1', 'Português'), _materia('m2', 'Direito')];
      final questoes = [_questao('m1', 10, 7), _questao('m2', 10, 3)];

      final primeiro = CicloEstudosService.gerar(
        materias: materias,
        questoes: questoes,
        minutosDisponiveisPorDia: 90,
      );
      final segundo = CicloEstudosService.gerar(
        materias: materias,
        questoes: questoes,
        minutosDisponiveisPorDia: 90,
      );

      expect(
        primeiro.map((b) => '${b.materiaId}:${b.minutos}').toList(),
        segundo.map((b) => '${b.materiaId}:${b.minutos}').toList(),
      );
    });

    test('matéria com 100% de acerto ainda recebe tempo mínimo no ciclo', () {
      final ciclo = CicloEstudosService.gerar(
        materias: [
          _materia('perfeita', 'Português'),
          _materia('fraca', 'Direito'),
        ],
        questoes: [_questao('perfeita', 10, 10), _questao('fraca', 10, 1)],
        minutosDisponiveisPorDia: 100,
      );

      final perfeita = ciclo.where((b) => b.materiaId == 'perfeita');
      expect(
        perfeita,
        isNotEmpty,
        reason: 'nenhuma matéria cadastrada deve ficar de fora do ciclo',
      );
      expect(perfeita.single.minutos, greaterThan(0));
    });
  });
}

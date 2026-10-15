import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/modelos/questao.dart';

void main() {
  group('Questao', () {
    test('round-trip paraMapa/fromMapa preserva todos os campos', () {
      final original = Questao(
        id: 'questao_1',
        banca: 'CESPE',
        ano: '2024',
        concurso: 'TJPI',
        materia: 'Direito Administrativo',
        topico: 'Licitações',
        enunciado: 'Qual o prazo...?',
        alternativas: const ['A', 'B', 'C'],
        gabarito: 1,
        comentario: 'comentário livre',
        createdAt: DateTime.utc(2026, 1, 1),
      );

      final restaurada = Questao.fromMapa(original.paraMapa());

      expect(restaurada.id, original.id);
      expect(restaurada.banca, original.banca);
      expect(restaurada.ano, original.ano);
      expect(restaurada.concurso, original.concurso);
      expect(restaurada.materia, original.materia);
      expect(restaurada.topico, original.topico);
      expect(restaurada.enunciado, original.enunciado);
      expect(restaurada.alternativas, original.alternativas);
      expect(restaurada.gabarito, original.gabarito);
      expect(restaurada.comentario, original.comentario);
    });

    test('alternativaGabaritoValida detecta índice fora da lista', () {
      const valida = Questao(
        id: 'q1',
        enunciado: 'e',
        alternativas: ['a', 'b'],
        gabarito: 1,
      );
      const invalida = Questao(
        id: 'q2',
        enunciado: 'e',
        alternativas: ['a', 'b'],
        gabarito: 5,
      );
      expect(valida.alternativaGabaritoValida, isTrue);
      expect(invalida.alternativaGabaritoValida, isFalse);
    });
  });

  group('FiltroQuestoes', () {
    const questao = Questao(
      id: 'q1',
      banca: 'FCC',
      ano: '2023',
      concurso: 'INSS',
      materia: 'Português',
      topico: 'Crase',
      enunciado: 'e',
      alternativas: ['a', 'b'],
      gabarito: 0,
    );

    test('filtro vazio combina com qualquer questão', () {
      expect(const FiltroQuestoes().combinaCom(questao), isTrue);
    });

    test('filtro por um único campo restringe corretamente', () {
      expect(const FiltroQuestoes(banca: 'FCC').combinaCom(questao), isTrue);
      expect(const FiltroQuestoes(banca: 'CESPE').combinaCom(questao), isFalse);
    });

    test('filtro combinando vários campos exige todos', () {
      expect(
        const FiltroQuestoes(
          banca: 'FCC',
          materia: 'Português',
        ).combinaCom(questao),
        isTrue,
      );
      expect(
        const FiltroQuestoes(
          banca: 'FCC',
          materia: 'Matemática',
        ).combinaCom(questao),
        isFalse,
      );
    });

    test('copyWith troca só o campo informado', () {
      const base = FiltroQuestoes(banca: 'FCC', ano: '2023');
      final atualizado = base.copyWith(ano: '2024');
      expect(atualizado.banca, 'FCC');
      expect(atualizado.ano, '2024');
    });
  });

  group('Caderno', () {
    test('round-trip paraMapa/fromMapa preserva o filtro', () {
      final original = Caderno(
        id: 'caderno_1',
        nome: 'Direito pra TJ',
        filtro: const FiltroQuestoes(banca: 'CESPE', materia: 'Direito'),
        createdAt: DateTime.utc(2026, 1, 1),
      );

      final restaurado = Caderno.fromMapa(original.paraMapa());

      expect(restaurado.id, original.id);
      expect(restaurado.nome, original.nome);
      expect(restaurado.filtro.banca, 'CESPE');
      expect(restaurado.filtro.materia, 'Direito');
      expect(restaurado.filtro.ano, '');
    });
  });
}

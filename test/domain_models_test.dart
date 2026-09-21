import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/domain/models/concurso.dart';
import 'package:tracker_editais/domain/models/domain_parse_exception.dart';
import 'package:tracker_editais/domain/models/materia.dart';
import 'package:tracker_editais/domain/models/questao.dart';
import 'package:tracker_editais/domain/models/sessao.dart';
import 'package:tracker_editais/domain/models/subtopico.dart';
import 'package:tracker_editais/domain/models/topico.dart';

void main() {
  group('modelos de domínio', () {
    test('Concurso normaliza alias legado e preserva campos extras', () {
      final concurso = Concurso.fromJson(<String, dynamic>{
        'id': 'c1',
        'titulo': 'Receita Federal',
        'banca': 'FGV',
        'contarEstatisticas': 1,
        'campoLegado': 'preservar',
      });

      expect(concurso.id, 'c1');
      expect(concurso.nome, 'Receita Federal');
      expect(concurso.contarEstatisticas, isTrue);
      expect(concurso.toJson()['campoLegado'], 'preservar');
      expect(concurso.toJson()['nome'], 'Receita Federal');
      expect(concurso.toJson().containsKey('titulo'), isFalse);
    });

    test('Concurso rejeita id obrigatório vazio', () {
      expect(
        () => Concurso.fromJson(<String, dynamic>{'id': '', 'nome': 'Edital'}),
        throwsA(isA<DomainParseException>()),
      );
    });

    test('Materia normaliza aliases de relacionamento', () {
      final materia = Materia.fromJson(<String, dynamic>{
        'id': 'm1',
        'id_concurso': 'c1',
        'titulo': 'Português',
        'ordem': 2,
      });

      expect(materia.concursoId, 'c1');
      expect(materia.nome, 'Português');
      expect(materia.toJson()['concursoId'], 'c1');
    });

    test('Topico rejeita tipo inválido em estudado', () {
      expect(
        () => Topico.fromJson(<String, dynamic>{
          'id': 't1',
          'materiaId': 'm1',
          'nome': 'Sintaxe',
          'estudado': 'sim',
        }),
        throwsA(isA<DomainParseException>()),
      );
    });

    test('Subtopico serializa relacionamento canônico', () {
      final subtopico = Subtopico.fromJson(<String, dynamic>{
        'id': 'st1',
        'topico_id': 't1',
        'nome': 'Concordância',
        'estudado': false,
      });

      expect(subtopico.toJson()['topicoId'], 't1');
      expect(subtopico.toJson().containsKey('topico_id'), isFalse);
    });

    test('Questao valida tipos de métricas', () {
      expect(
        () => Questao.fromJson(<String, dynamic>{
          'id': 'q1',
          'resolvidas': '10',
          'acertos': 8,
        }),
        throwsA(isA<DomainParseException>()),
      );

      final questao = Questao.fromJson(<String, dynamic>{
        'id': 'q2',
        'concursoId': 'c1',
        'materiaId': 'm1',
        'resolvidas': 10,
        'acertos': 8,
      });
      expect(questao.resolvidas, 10);
      expect(questao.acertos, 8);
    });

    test('Sessao exige campos estruturais e duração inteira', () {
      final sessao = Sessao.fromJson(<String, dynamic>{
        'id': 's1',
        'concursoId': 'c1',
        'materiaId': 'm1',
        'data': '2026-09-21',
        'duracaoSegundos': 1800,
        'sincronizado': 0,
      });

      expect(sessao.duracaoSegundos, 1800);
      expect(sessao.toJson()['concursoId'], 'c1');

      expect(
        () => Sessao.fromJson(<String, dynamic>{
          'id': 's2',
          'concursoId': 'c1',
          'materiaId': 'm1',
          'data': '2026-09-21',
          'duracaoSegundos': '1800',
        }),
        throwsA(isA<DomainParseException>()),
      );
    });
  });
}

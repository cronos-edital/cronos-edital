import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/utils/collection_deduplicator.dart';

void main() {
  group('CollectionDeduplicator', () {
    test('preserva tópicos com mesmo nome quando os IDs são diferentes', () {
      final result = CollectionDeduplicator.deduplicate('ct_topicos', [
        {'id': 'topico-1', 'materiaId': 'mat-1', 'nome': 'Princípios'},
        {'id': 'topico-2', 'materiaId': 'mat-1', 'nome': 'Princípios'},
      ]);

      expect(result.records, hasLength(2));
      expect(result.removed, isEmpty);
      expect(result.usedNameFallback, isFalse);
    });

    test('mesmo ID é a mesma entidade e mantém a versão mais recente', () {
      final result = CollectionDeduplicator.deduplicate('ct_topicos', [
        {
          'id': 'topico-1',
          'materiaId': 'mat-1',
          'nome': 'Princípios',
          'estudado': false,
        },
        {
          'id': 'topico-1',
          'materiaId': 'mat-1',
          'nome': 'Princípios',
          'estudado': true,
        },
      ]);

      expect(result.records, hasLength(1));
      expect((result.records.single as Map)['estudado'], isTrue);
      expect(result.removed, hasLength(1));
      expect(result.usedNameFallback, isFalse);
    });

    test('nome é fallback explícito apenas quando tópico não possui ID', () {
      final result = CollectionDeduplicator.deduplicate('ct_topicos', [
        {'materiaId': 'mat-1', 'nome': 'Princípios', 'estudado': false},
        {'materiaId': 'mat-1', 'nome': ' princípios ', 'estudado': true},
      ]);

      expect(result.records, hasLength(1));
      expect((result.records.single as Map)['estudado'], isTrue);
      expect(result.removed, hasLength(1));
      expect(result.usedNameFallback, isTrue);
    });

    test('fallback não mistura tópicos iguais de matérias diferentes', () {
      final result = CollectionDeduplicator.deduplicate('ct_topicos', [
        {'materiaId': 'mat-1', 'nome': 'Princípios'},
        {'materiaId': 'mat-2', 'nome': 'Princípios'},
      ]);

      expect(result.records, hasLength(2));
      expect(result.removed, isEmpty);
      expect(result.usedNameFallback, isTrue);
    });

    test('coleção sem regra de fallback preserva registros sem ID', () {
      final result = CollectionDeduplicator.deduplicate('ct_questoes', [
        {'nome': 'Questão repetida'},
        {'nome': 'Questão repetida'},
      ]);

      expect(result.records, hasLength(2));
      expect(result.removed, isEmpty);
      expect(result.usedNameFallback, isFalse);
    });
  });
}

import 'package:cronos_edital/servicos/arvore_pastas.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> p(String id, String nome, [String? pai]) => {
  'id': id,
  'nome': nome,
  'paiId': ?pai,
};

void main() {
  group('ArvorePastas', () {
    test('filhos e raiz', () {
      final a = ArvorePastas([
        p('a', 'Direito'),
        p('b', 'Const.', 'a'),
        p('c', 'Port.'),
      ]);
      expect(a.filhos(null).map((x) => x['id']), ['a', 'c']);
      expect(a.filhos('a').map((x) => x['id']), ['b']);
    });

    test('pai inexistente vira raiz', () {
      final a = ArvorePastas([p('b', 'Órfã', 'sumiu')]);
      expect(a.paiEfetivo('b'), isNull);
      expect(a.filhos(null).map((x) => x['id']), ['b']);
    });

    test('ciclo vira raiz sem apagar ninguém', () {
      final a = ArvorePastas([
        p('a', 'A', 'b'),
        p('b', 'B', 'a'),
        p('c', 'C', 'a'),
      ]);
      expect(a.filhos(null).map((x) => x['id']).toSet(), {'a', 'b'});
      expect(a.caminho('c').map((x) => x['id']), isNotEmpty);
      expect(a.profundidade('c'), lessThan(10));
    });

    test('caminho e profundidade', () {
      final a = ArvorePastas([p('a', 'A'), p('b', 'B', 'a'), p('c', 'C', 'b')]);
      expect(a.caminho('c').map((x) => x['nome']), ['A', 'B', 'C']);
      expect(a.profundidade('a'), 1);
      expect(a.profundidade('c'), 3);
    });

    test('descendentes', () {
      final a = ArvorePastas([
        p('a', 'A'),
        p('b', 'B', 'a'),
        p('c', 'C', 'b'),
        p('d', 'D'),
      ]);
      expect(a.descendentes('a'), {'b', 'c'});
      expect(a.descendentes('d'), isEmpty);
    });

    test('altura da subárvore', () {
      final a = ArvorePastas([p('a', 'A'), p('b', 'B', 'a'), p('c', 'C', 'b')]);
      expect(a.alturaSubarvore('a'), 3);
      expect(a.alturaSubarvore('c'), 1);
    });

    test('nome repetido entre irmãs ignora caixa e acento', () {
      final a = ArvorePastas([p('a', 'Língua'), p('b', 'Sub', 'a')]);
      expect(a.nomeEmUso('LINGUA', null), isTrue);
      expect(a.nomeEmUso('lingua', null, ignorar: 'a'), isFalse);
      expect(a.nomeEmUso('Língua', 'a'), isFalse);
      expect(a.nomeEmUso('sub', 'a'), isTrue);
    });

    test('pode mover: não para si nem descendente; respeita 5 níveis', () {
      final a = ArvorePastas([
        p('a', 'A'),
        p('b', 'B', 'a'),
        p('c', 'C', 'b'),
        p('d', 'D', 'c'),
        p('e', 'E', 'd'),
        p('x', 'X'),
      ]);
      expect(a.podeMover('a', 'a'), isFalse);
      expect(a.podeMover('a', 'c'), isFalse);
      expect(a.podeMover('b', null), isTrue);
      // X (altura 1) sob E (profundidade 5) → 6: recusa.
      expect(a.podeMover('x', 'e'), isFalse);
      // A (altura 5) sob X (profundidade 1) → 6: recusa.
      expect(a.podeMover('a', 'x'), isFalse);
      expect(a.podeMover('x', 'd'), isTrue);
    });

    test('contagem de itens inclui subpastas', () {
      final a = ArvorePastas([p('a', 'A'), p('b', 'B', 'a')]);
      final itens = [
        {'pastaId': 'a'},
        {'pastaId': 'b'},
        {'pastaId': 'b'},
        <String, dynamic>{},
        {'pastaId': 'sumiu'},
      ];
      expect(a.contarItens('a', itens), 3);
      expect(a.contarItens('b', itens), 2);
      expect(
        a.itensDiretos(null, itens).length,
        2,
      ); // sem pasta + pasta inexistente
    });
  });
}

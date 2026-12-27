import 'dart:typed_data';

import 'package:cronos_edital/anki/apkg_import.dart';
import 'package:cronos_edital/ankidroid/importar_do_ankidroid.dart';
import 'package:cronos_edital/widgets/selecao_importacao_anki.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ImportacaoAnki _importacao() => ImportacaoAnki(
  decksNovos: [
    {'id': 'p', 'nome': 'Direito', 'parentId': null},
    {'id': 'f', 'nome': 'Penal', 'parentId': 'p'},
    {'id': 'o', 'nome': 'Outro', 'parentId': null},
  ],
  cardsNovos: [
    {'id': 'c1', 'deckId': 'f', 'front': '<b>Dolo</b> eventual', 'back': 'x'},
    {
      'id': 'c2',
      'deckId': 'o',
      'front': 'Crase',
      'back': 'y',
      'midias': ['a.png'],
    },
    {
      'id': 'c3',
      'deckId': 'f',
      'front': 'Culpa {{c1::consciente}}',
      'back': 'z',
    },
  ],
  log: [
    {'cardId': 'c1', 'quality': 'good'},
    {'cardId': 'c2', 'quality': 'good'},
  ],
  midias: {'a.png': Uint8List(1), 'b.png': Uint8List(1)},
  duplicados: 0,
  semConteudo: 0,
  tiposIgnorados: {},
  midiaIgnorada: 0,
  revisoes: 2,
);

void main() {
  test('apenas() mantem so cards, pais de baralho, log e midia escolhidos', () {
    final r = _importacao().apenas({'c1'});
    expect(r.cardsNovos.map((c) => c['id']), ['c1']);
    expect(r.decksNovos.map((d) => d['id']).toSet(), {'p', 'f'});
    expect(r.log.length, 1);
    expect(r.midias, isEmpty);
    expect(_importacao().apenas({'c1', 'c2', 'c3'}).cardsNovos.length, 3);
  });

  test('textoSimplesCard tira HTML e cloze', () {
    expect(textoSimplesCard('<b>Dolo</b>&nbsp;eventual'), 'Dolo eventual');
    expect(
      textoSimplesCard('Culpa {{c1::consciente::dica}}'),
      'Culpa consciente',
    );
  });

  testWidgets('busca, filtro de baralho e importacao do que foi marcado', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ImportacaoAnki? saida;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => saida = await selecionarCardsAnki(
              context,
              resultado: _importacao(),
              origem: 'teste.apkg',
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Importar (3)'), findsOneWidget);
    expect(find.text('Dolo eventual'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'crase');
    await tester.pump();
    expect(find.text('Crase'), findsOneWidget);
    expect(find.text('Dolo eventual'), findsNothing);

    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    await tester.tap(find.text('Dolo eventual'));
    await tester.pump();
    expect(find.text('Importar (2)'), findsOneWidget);

    await tester.tap(find.text('Importar (2)'));
    await tester.pumpAndSettle();
    expect(saida!.cardsNovos.map((c) => c['id']), ['c2', 'c3']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('escolha pesquisavel de baralho do AnkiDroid', (tester) async {
    BaralhoAnkiDroid? escolhido;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                escolhido = await escolherBaralhoAnkiDroid(context, const [
                  BaralhoAnkiDroid(1, 'Direito'),
                  BaralhoAnkiDroid(2, 'Direito::Penal'),
                  BaralhoAnkiDroid(3, 'Portugues'),
                ]),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'penal');
    await tester.pump();
    expect(find.text('Portugues'), findsNothing);
    await tester.tap(find.text('Direito › Penal'));
    await tester.pumpAndSettle();
    expect(escolhido!.id, 2);
  });
}

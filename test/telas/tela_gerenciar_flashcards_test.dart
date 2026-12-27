import 'dart:convert';
import 'dart:io';

import 'package:cronos_edital/telas/tela_gerenciar_flashcards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> _assentar(WidgetTester tester, {int voltas = 30}) async {
  for (var i = 0; i < voltas; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  setUpAll(() async {
    final pasta = await Directory.systemTemp.createTemp('cronos_gerenciar_');
    addTearDown(() => pasta.delete(recursive: true));
    await databaseFactory.setDatabasesPath(pasta.path);
  });

  testWidgets('busca por texto e filtro de suspensos', (tester) async {
    tester.view.physicalSize = const Size(1000, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'ct_flashcards': jsonEncode([
        {
          'id': 'a',
          'deckId': 'd1',
          'front': 'Crase antes de verbo',
          'back': 'x',
        },
        {'id': 'b', 'deckId': 'd1', 'front': 'Habeas corpus', 'back': 'y'},
        {
          'id': 'c',
          'deckId': 'd1',
          'front': 'Mandado de segurança',
          'back': 'z',
          'suspended': true,
        },
      ]),
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: TelaGerenciarFlashcards(deckId: 'd1', nomeBaralho: 'Deck'),
      ),
    );
    await _assentar(tester);

    expect(find.text('Crase antes de verbo'), findsOneWidget);
    expect(find.text('Habeas corpus'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'habeas');
    await tester.pump();
    expect(find.text('Habeas corpus'), findsOneWidget);
    expect(find.text('Crase antes de verbo'), findsNothing);

    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.text('Suspensos'));
    await tester.pump();
    expect(find.text('Mandado de segurança'), findsOneWidget);
    expect(find.text('Habeas corpus'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump();
    expect(find.text('Nenhum card encontrado.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

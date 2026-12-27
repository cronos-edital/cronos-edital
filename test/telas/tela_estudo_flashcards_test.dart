import 'dart:convert';
import 'dart:io';

import 'package:cronos_edital/app_theme.dart';
import 'package:cronos_edital/db/app_storage.dart';
import 'package:cronos_edital/telas/tela_estudo_flashcards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Map<String, dynamic> _card(String id, String frente) => {
  'id': id,
  'deckId': 'd1',
  'concursoId': 'e1',
  'type': 'flip',
  'front': frente,
  'back': 'Verso de $frente',
};

Future<void> _assentar(WidgetTester tester, {int voltas = 40}) async {
  for (var i = 0; i < voltas; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _abrir(WidgetTester tester, {ThemeData? tema}) async {
  tester.view.physicalSize = const Size(1000, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final cards = [_card('c1', 'Primeiro'), _card('c2', 'Segundo')];
  SharedPreferences.setMockInitialValues({
    'ct_flashcards': jsonEncode(cards),
    'ct_flashcard_log': jsonEncode([]),
    'ct_flashcard_decks': jsonEncode([
      {'id': 'd1', 'concursoId': 'e1', 'nome': 'Deck'},
    ]),
  });
  await tester.pumpWidget(
    MaterialApp(
      theme: tema ?? AppTheme.light,
      home: TelaEstudoFlashcards(
        concursoId: 'e1',
        cards: cards,
        titulo: 'Estudo',
      ),
    ),
  );
  await _assentar(tester, voltas: 3);
}

Future<List<dynamic>> _log() async {
  final prefs = await AppStorage.getInstance();
  return jsonDecode(prefs.getString('ct_flashcard_log') ?? '[]') as List;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  setUpAll(() async {
    final pasta = await Directory.systemTemp.createTemp('cronos_estudo_');
    addTearDown(() => pasta.delete(recursive: true));
    await databaseFactory.setDatabasesPath(pasta.path);
  });

  testWidgets('responder avanca e desfazer volta ao mesmo card e limpa o log', (
    tester,
  ) async {
    await _abrir(tester);
    expect(find.text('Card 1/2'), findsOneWidget);

    await tester.tap(find.text('Primeiro'));
    await _assentar(tester, voltas: 3);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Bom'));
    await _assentar(tester);
    expect(find.text('Card 2/2'), findsOneWidget);
    expect((await tester.runAsync(_log))!.length, 1);

    await tester.tap(find.byTooltip('Desfazer última resposta'));
    await _assentar(tester);
    expect(find.text('Card 1/2'), findsOneWidget);
    expect((await tester.runAsync(_log))!, isEmpty);

    final prefs = (await tester.runAsync(AppStorage.getInstance))!;
    final salvos = jsonDecode(prefs.getString('ct_flashcards')!) as List;
    final c1 = salvos.firstWhere((c) => c['id'] == 'c1') as Map;
    expect(c1['srs'], isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('segue o tema claro (fundo nao e o escuro fixo)', (tester) async {
    await _abrir(tester);
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(scaffold.backgroundColor, isNull);
    final fundo = Theme.of(
      tester.element(find.byType(Scaffold).first),
    ).scaffoldBackgroundColor;
    expect(fundo, AppTheme.light.scaffoldBackgroundColor);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desfazer fica desligado ate a primeira resposta', (
    tester,
  ) async {
    await _abrir(tester);
    final botao = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.undo),
    );
    expect(botao.onPressed, isNull);
  });
}

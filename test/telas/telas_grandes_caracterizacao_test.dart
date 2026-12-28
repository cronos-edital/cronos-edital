// Testes de caracterizacao das telas grandes (flashcards, biblioteca,
// cronometro): travam o comportamento visivel antes de reorganizar o codigo.
import 'dart:convert';
import 'dart:io';

import 'package:cronos_edital/cronometro_screen.dart';
import 'package:cronos_edital/telas/tela_biblioteca.dart';
import 'package:cronos_edital/telas/tela_flashcards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// O banco FFI responde fora do relogio falso dos testes.
Future<void> _assentar(WidgetTester tester, {int voltas = 30}) async {
  for (var i = 0; i < voltas; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void _dados() {
  SharedPreferences.setMockInitialValues({
    'ct_concursos': jsonEncode([
      {'id': 'e1', 'nome': 'Edital A', 'titulo': 'Edital A'},
    ]),
    'ct_materias': jsonEncode([
      {'id': 'm1', 'concursoId': 'e1', 'nome': 'Português', 'ordem': 1},
    ]),
    'ct_topicos': jsonEncode([]),
    'ct_sessoes': jsonEncode([]),
    'ct_questoes': jsonEncode([]),
    'ct_flashcard_decks': jsonEncode([
      {'id': 'd1', 'concursoId': 'e1', 'nome': 'Crase'},
    ]),
    'ct_flashcards': jsonEncode([
      {
        'id': 'c1',
        'deckId': 'd1',
        'concursoId': 'e1',
        'frente': 'Quando usar crase?',
        'verso': 'Antes de palavras femininas com artigo.',
      },
    ]),
    'ct_recursos': jsonEncode([
      {
        'id': 'r1',
        'titulo': 'Apostila de Crase',
        'tipo': 'link',
        'url': 'https://exemplo.com/crase',
        'materiaId': 'm1',
      },
    ]),
  });
}

Future<void> _abrir(WidgetTester tester, Widget tela) async {
  tester.view.physicalSize = const Size(1000, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  _dados();
  await tester.pumpWidget(MaterialApp(home: tela));
  await _assentar(tester, voltas: 60);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  setUpAll(() async {
    final pasta = await Directory.systemTemp.createTemp('cronos_telas_');
    addTearDown(() => pasta.delete(recursive: true));
    await databaseFactory.setDatabasesPath(pasta.path);
  });

  testWidgets('flashcards: lista o baralho do concurso', (tester) async {
    await _abrir(
      tester,
      const TelaFlashcardsMobile(concurso: {'id': 'e1', 'nome': 'Edital A'}),
    );
    expect(find.byType(TelaFlashcardsMobile), findsOneWidget);
    expect(find.text('Crase'), findsOneWidget);
    expect(find.text('Flashcards — Edital A'), findsOneWidget);
    expect(find.text('TOTAL DE CARDS'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('flashcards: menu de importacao oferece JSON, CSV e Anki', (
    tester,
  ) async {
    await _abrir(
      tester,
      const TelaFlashcardsMobile(concurso: {'id': 'e1', 'nome': 'Edital A'}),
    );
    await tester.tap(find.byTooltip('Importar JSON, CSV ou .apkg'));
    await _assentar(tester, voltas: 5);
    expect(find.text('Importar JSON'), findsOneWidget);
    expect(find.text('Importar CSV'), findsOneWidget);
    expect(
      find.text('Importar do Anki (.apkg, .colpkg ou .zip)'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('biblioteca: mostra as 6 abas (com Links) e o campo de busca', (
    tester,
  ) async {
    await _abrir(tester, const TelaBiblioteca());
    expect(find.byType(Tab), findsNWidgets(6));
    expect(find.text('Links'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('biblioteca: menu + oferece importar e abre dialogo do YouTube', (
    tester,
  ) async {
    await _abrir(tester, const TelaBiblioteca());
    await tester.tap(find.byIcon(Icons.add));
    await _assentar(tester, voltas: 5);
    expect(find.text('Importar PDF'), findsOneWidget);
    expect(find.text('Importar EPUB'), findsOneWidget);
    expect(find.text('Importar Nota'), findsOneWidget);
    expect(find.text('🔗 Link (site, aula, material)'), findsOneWidget);

    await tester.tap(find.text('📺 Vídeo do YouTube'));
    await _assentar(tester, voltas: 5);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.byType(TextField), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cronometro: abre em modo livre com 00:00 e botao de iniciar', (
    tester,
  ) async {
    await _abrir(tester, const CronometroScreen());
    expect(find.byType(CronometroScreen), findsOneWidget);
    expect(find.textContaining('00:00'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}

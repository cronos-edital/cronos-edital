import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:cronos_edital/desktop/casca_desktop.dart';
import 'package:cronos_edital/main.dart';
import 'package:cronos_edital/mobile/casca_mobile.dart';
import 'package:cronos_edital/telas/tela_materia.dart';

const _plataforma = TargetPlatformVariant({TargetPlatform.linux});

Future<void> _abrirApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1600, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    'ct_concursos': jsonEncode([
      {'id': 'e1', 'nome': 'Edital A', 'titulo': 'Edital A'},
    ]),
    'ct_materias': jsonEncode([
      {'id': 'm1', 'concursoId': 'e1', 'nome': 'Português', 'ordem': 1},
      {'id': 'm2', 'concursoId': 'e1', 'nome': 'Direito', 'ordem': 2},
    ]),
    'ct_topicos': jsonEncode([
      {'id': 't1', 'materiaId': 'm1', 'nome': 'Crase'},
      {'id': 't2', 'materiaId': 'm2', 'nome': 'Atos'},
    ]),
  });
  await tester.pumpWidget(const CronosEditalApp());
  await _assentar(tester);
}

/// O banco FFI responde fora do relógio falso dos testes.
Future<void> _assentar(WidgetTester tester) async {
  for (var i = 0; i < 80; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  // Banco só deste arquivo: o padrão é compartilhado e sobrevive entre execuções.
  setUpAll(() async {
    final pasta = await Directory.systemTemp.createTemp('cronos_desktop_');
    addTearDown(() => pasta.delete(recursive: true));
    await databaseFactory.setDatabasesPath(pasta.path);
  });

  testWidgets(
    'no computador abre com menu lateral e tabela de concursos',
    (tester) async {
      await _abrirApp(tester);

      expect(find.byType(CascaDesktop), findsOneWidget);
      expect(find.byType(DataTable), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: _plataforma,
  );

  testWidgets(
    'o edital mostra matérias e a matéria escolhida lado a lado',
    (tester) async {
      await _abrirApp(tester);

      await tester.tap(find.text('Edital A'));
      await _assentar(tester);

      expect(find.byType(TelaMateriaDetalhes), findsOneWidget);
      expect(find.text('Crase'), findsOneWidget);

      await tester.tap(find.text('Direito').first);
      await _assentar(tester);
      expect(find.text('Atos'), findsOneWidget);
      expect(find.text('Crase'), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _assentar(tester);
      expect(find.byType(DataTable), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: _plataforma,
  );

  testWidgets('Ctrl+2 troca para a agenda', (tester) async {
    await _abrirApp(tester);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await _assentar(tester);

    expect(find.byType(DataTable), findsNothing);
    expect(tester.takeException(), isNull);
  }, variant: _plataforma);

  testWidgets('no Android continua a tela de toque', (tester) async {
    await _abrirApp(tester);

    expect(find.byType(CascaDesktop), findsNothing);
    expect(find.byType(CascaMobile), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}

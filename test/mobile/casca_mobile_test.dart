import 'dart:convert';
import 'dart:io';

import 'package:cronos_edital/cronometro_screen.dart';
import 'package:cronos_edital/main.dart';
import 'package:cronos_edital/mobile/casca_mobile.dart';
import 'package:cronos_edital/telas/tela_agenda.dart';
import 'package:cronos_edital/telas/tela_banco_questoes.dart';
import 'package:cronos_edital/telas/tela_mais.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> _abrirApp(WidgetTester tester) async {
  // Fonte de teste (Ahem) e larga: largura maior evita overflow alheio ao menu.
  tester.view.physicalSize = const Size(1000, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    'ct_concursos': jsonEncode([
      {'id': 'e1', 'nome': 'Edital A', 'titulo': 'Edital A'},
    ]),
  });
  await tester.pumpWidget(const CronosEditalApp());
  await _assentar(tester);
}

/// O banco FFI responde fora do relógio falso dos testes.
Future<void> _assentar(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tocarAba(WidgetTester tester, String rotulo) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text(rotulo),
    ),
  );
  await _assentar(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  setUpAll(() async {
    final pasta = await Directory.systemTemp.createTemp('cronos_mobile_');
    addTearDown(() => pasta.delete(recursive: true));
    await databaseFactory.setDatabasesPath(pasta.path);
  });

  testWidgets('abre com barra inferior de 5 destinos e sem FAB', (
    tester,
  ) async {
    await _abrirApp(tester);

    expect(find.byType(CascaMobile), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('troca de aba mostra Agenda, Questões e Mais', (tester) async {
    await _abrirApp(tester);

    await _tocarAba(tester, 'Agenda');
    expect(find.byType(TelaAgenda), findsOneWidget);

    await _tocarAba(tester, 'Questões');
    expect(find.byType(TelaBancoQuestoes), findsOneWidget);

    await _tocarAba(tester, 'Mais');
    expect(find.byType(TelaMais), findsOneWidget);
    expect(find.text('Matérias'), findsOneWidget);
    expect(find.text('Sobre'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cada aba guarda a própria pilha ao trocar', (tester) async {
    await _abrirApp(tester);

    await _tocarAba(tester, 'Mais');
    await tester.tap(find.text('Metas'));
    await _assentar(tester);
    expect(find.byType(TelaMais), findsNothing);

    await _tocarAba(tester, 'Agenda');
    await _tocarAba(tester, 'Mais');
    // Continua em "Metas", sem voltar à lista.
    expect(find.byType(TelaMais), findsNothing);

    // Tocar de novo na aba ativa volta à raiz dela.
    await _tocarAba(tester, 'Mais');
    expect(find.byType(TelaMais), findsOneWidget);
  });

  testWidgets('Estudar abre o cronômetro em tela cheia', (tester) async {
    await _abrirApp(tester);

    await _tocarAba(tester, 'Estudar');
    expect(find.byType(CronometroScreen), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('voltar sai da aba secundária para o Início', (tester) async {
    await _abrirApp(tester);

    await _tocarAba(tester, 'Agenda');
    expect(find.byType(TelaAgenda), findsOneWidget);

    await tester.binding.handlePopRoute();
    await _assentar(tester);
    expect(find.byType(TelaAgenda), findsNothing);
    expect(find.byType(CascaMobile), findsOneWidget);
  });
}

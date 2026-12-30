import 'dart:convert';

import 'package:cronos_edital/cronometro_screen.dart';
import 'package:cronos_edital/db/app_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

late AppStorage _s;

Future<void> _semear() async {
  await _s.setString(
    'ct_concursos',
    jsonEncode([
      {'id': 'c1', 'nome': 'BNB'},
    ]),
  );
  await _s.setString(
    'ct_materias',
    jsonEncode([
      {'id': 'm1', 'concursoId': 'c1', 'nome': 'Português'},
    ]),
  );
  await _s.setString(
    'ct_topicos',
    jsonEncode([
      {'id': 't1', 'materiaId': 'm1', 'nome': 'Sintaxe'},
      {'id': 't2', 'materiaId': 'm1', 'nome': 'Ortografia'},
    ]),
  );
  await _s.setString(
    'ct_subtopicos',
    jsonEncode([
      {'id': 's1', 'topicoId': 't1', 'nome': 'Crase', 'estudado': true},
      {'id': 's2', 'topicoId': 't1', 'nome': 'Pontuação', 'estudado': false},
      {'id': 's3', 'topicoId': 't1', 'nome': 'Regência', 'estudado': false},
    ]),
  );
}

Future<void> _abrir(
  WidgetTester tester, {
  String? topico,
  Size tela = const Size(500, 1800),
}) async {
  tester.view.physicalSize = tela;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.runAsync(_semear);
  await tester.pumpWidget(
    MaterialApp(
      home: CronometroScreen(
        concursoIdInicial: 'c1',
        materiaIdInicial: 'm1',
        topicoIdInicial: topico,
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _s = await AppStorage.getInstance();
  });

  testWidgets('tópico com subtópicos mostra o seletor e o resumo', (
    tester,
  ) async {
    await _abrir(tester, topico: 't1');
    expect(find.text('Tópico inteiro (sem subtópico)'), findsOneWidget);
    expect(find.byKey(const Key('resumo-subtopicos')), findsOneWidget);
    expect(find.text('1 de 3 subtópicos estudados'), findsOneWidget);
  });

  testWidgets('tópico sem subtópicos: sem seletor de subtópico', (
    tester,
  ) async {
    await _abrir(tester, topico: 't2');
    expect(find.text('Tópico inteiro (sem subtópico)'), findsNothing);
    expect(find.byKey(const Key('resumo-subtopicos')), findsNothing);
  });

  testWidgets('sem tópico escolhido: sem seletor de subtópico', (tester) async {
    await _abrir(tester);
    expect(find.text('Tópico inteiro (sem subtópico)'), findsNothing);
  });

  testWidgets('lista pendentes primeiro e marca os estudados com ✓', (
    tester,
  ) async {
    await _abrir(tester, topico: 't1');
    await tester.tap(find.text('Tópico inteiro (sem subtópico)'));
    await tester.pump(const Duration(milliseconds: 500));
    final y = {
      for (final n in ['Pontuação', 'Regência', '✓ Crase'])
        n: tester.getTopLeft(find.text(n).last).dy,
    };
    expect(y['Pontuação']!, lessThan(y['Regência']!));
    expect(y['Regência']!, lessThan(y['✓ Crase']!));
  });

  testWidgets('celular pequeno: iniciar continua visível com o seletor de '
      'subtópico (relógio fixo embaixo)', (tester) async {
    const tela = Size(400, 760);
    await _abrir(tester, topico: 't1', tela: tela);
    expect(find.byKey(const Key('painel-relogio-fixo')), findsOneWidget);
    final play = tester.getRect(find.byIcon(Icons.play_arrow).first);
    expect(play.bottom, lessThanOrEqualTo(tela.height));
    expect(play.top, greaterThanOrEqualTo(0));
    // E o toque realmente chega no botão (nada sobreposto).
    await tester.tap(find.byIcon(Icons.play_arrow).first);
    await tester.pump();
    expect(find.byIcon(Icons.pause), findsWidgets);
  });

  testWidgets('celular: painel do relógio compacto e botões com toque >= 48', (
    tester,
  ) async {
    await _abrir(tester, topico: 't1', tela: const Size(400, 760));
    final painel = tester.getSize(find.byKey(const Key('painel-relogio-fixo')));
    // Antes: ~270 px (relógio 84 + botões 80 + espaços). Compacto: bem menos.
    expect(painel.height, lessThan(160));
    for (final icone in [Icons.play_arrow, Icons.stop]) {
      final r = tester.getSize(
        find
            .ancestor(of: find.byIcon(icone), matching: find.byType(Container))
            .first,
      );
      expect(r.shortestSide, greaterThanOrEqualTo(48));
    }
    // O relógio ainda é legível.
    final relogio = tester.widget<Text>(find.text('00:00'));
    expect(relogio.style!.fontSize, greaterThanOrEqualTo(44));
  });

  testWidgets('computador mantém o relógio grande', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await _abrir(tester, topico: 't1', tela: const Size(1400, 900));
      final relogio = tester.widget<Text>(find.text('00:00'));
      expect(relogio.style!.fontSize, 84);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

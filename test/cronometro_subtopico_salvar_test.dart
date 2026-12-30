import 'dart:convert';

import 'package:cronos_edital/cronometro_screen.dart';
import 'package:cronos_edital/db/app_storage.dart';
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

Future<void> _abrir(WidgetTester tester, {String? topico}) async {
  tester.view.physicalSize = const Size(500, 1800);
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

Future<void> _cronometrar(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.play_arrow).first);
  await tester.pump();
  // O relógio do cronômetro usa DateTime.now() real: espera tempo real.
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 2200)),
  );
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
  await tester.tap(find.byIcon(Icons.pause).first);
  await tester.pump();
  await tester.tap(find.byIcon(Icons.stop).first);
  await tester.pump(const Duration(milliseconds: 300));
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _escolherSubtopico(WidgetTester tester, String nome) async {
  await tester.tap(find.text('Tópico inteiro (sem subtópico)'));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.tap(find.text(nome).last);
  await tester.pump(const Duration(milliseconds: 500));
}

bool? _estudado(String id) {
  final subs = jsonDecode(_s.getString('ct_subtopicos')!) as List;
  return (subs.firstWhere((e) => e['id'] == id) as Map)['estudado'] as bool?;
}

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _s = await AppStorage.getInstance();
  });

  // Um único teste de gravação por arquivo: a fila de escrita do AppStorage
  // continua pendente no relógio falso e atrapalharia o teste seguinte.
  testWidgets('salvar com subtópico pergunta e marca como estudado', (
    tester,
  ) async {
    await _abrir(tester, topico: 't1');
    await _escolherSubtopico(tester, 'Pontuação');
    await _cronometrar(tester);

    expect(find.text('Marcar como estudado?'), findsOneWidget);
    expect(find.textContaining('Pontuação'), findsWidgets);
    await tester.tap(find.text('Sim, estudado'));
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(_estudado('s2'), isTrue);
    expect(_estudado('s3'), isFalse);
  });
}

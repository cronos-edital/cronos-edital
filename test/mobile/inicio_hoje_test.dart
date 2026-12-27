import 'dart:convert';

import 'package:cronos_edital/telas/tela_inicial.dart';
import 'package:cronos_edital/widgets/tela_inicial/cartao_hoje.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void _dados({Map<String, Object> extra = const {}}) {
  SharedPreferences.setMockInitialValues({
    'ct_concursos': jsonEncode([
      {'id': 'e1', 'titulo': 'Edital A', 'nome': 'Edital A'},
    ]),
    'ct_materias': jsonEncode([]),
    'ct_sessoes': jsonEncode([]),
    'ct_questoes': jsonEncode([]),
    ...extra,
  });
}

Future<void> _abrir(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1000, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(home: TelaInicialMobile()));
  await tester.pump(const Duration(seconds: 2));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  testWidgets('Início abre com o cartão Hoje e o botão Estudar agora', (
    tester,
  ) async {
    _dados();
    await _abrir(tester);

    expect(find.byType(CartaoHoje), findsOneWidget);
    expect(find.text('Estudar agora'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('concursos vêm antes do Desempenho, que começa recolhido', (
    tester,
  ) async {
    _dados();
    await _abrir(tester);

    final yHoje = tester.getTopLeft(find.byType(CartaoHoje)).dy;
    final yConcursos = tester.getTopLeft(find.text('Novo concurso')).dy;
    final yDesempenho = tester.getTopLeft(find.text('Desempenho')).dy;
    expect(yHoje, lessThan(yConcursos));
    expect(yConcursos, lessThan(yDesempenho));
    expect(find.text('Ranking de matérias'), findsNothing);
  });

  testWidgets('estado aberto do Desempenho é guardado', (tester) async {
    _dados();
    await _abrir(tester);

    await tester.tap(find.text('Desempenho'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('inicio_desempenho_aberto'), isTrue);
  });

  testWidgets('lembra o Desempenho aberto ao reabrir', (tester) async {
    _dados(extra: {'inicio_desempenho_aberto': true});
    await _abrir(tester);
    await tester.pumpAndSettle();

    final tile = tester.widget<ExpansionTile>(find.byType(ExpansionTile));
    expect(tile.initiallyExpanded, isTrue);
  });

  testWidgets('cartão Hoje cabe com fonte a 200%', (tester) async {
    _dados();
    tester.view.physicalSize = const Size(1000, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: const TelaInicialMobile(),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(CartaoHoje), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

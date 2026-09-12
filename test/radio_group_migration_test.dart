import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/telas/tela_inicial.dart';
import 'package:tracker_editais/telas/tela_novo_flashcard.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  testWidgets('seletor de tema usa RadioGroup e permite escolher o tema', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'ct_concursos': jsonEncode([]),
      'ct_materias': jsonEncode([]),
      'ct_sessoes': jsonEncode([]),
      'ct_questoes': jsonEncode([]),
    });

    await tester.pumpWidget(const MaterialApp(home: TelaInicialMobile()));
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.byTooltip('Tema'));
    await tester.pump();

    expect(find.byType(RadioGroup<ThemeMode>), findsOneWidget);
    expect(find.byType(RadioListTile<ThemeMode>), findsNWidgets(3));

    await tester.tap(find.text('Claro'));
    await tester.pump();
    expect(find.text('Tema do app'), findsNothing);
  });

  testWidgets('opções do quiz usam RadioGroup para selecionar a resposta', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: TelaNovoFlashcard(
          concursoId: 'concurso-1',
          decks: [
            {'id': 'deck-1', 'nome': 'Geral'},
          ],
        ),
      ),
    );

    await tester.tap(find.text('Múltipla escolha'));
    await tester.pump();

    expect(find.byType(RadioGroup<int>), findsOneWidget);
    expect(find.byType(Radio<int>), findsNWidgets(4));

    await tester.tap(find.byType(Radio<int>).at(2));
    await tester.pump();
    expect(tester.widget<Radio<int>>(find.byType(Radio<int>).at(2)).value, 2);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/telas/tela_biblioteca.dart';

void main() {
  setUpAll(() {
    // TelaBiblioteca carrega matérias e recursos de forma assíncrona.
    // Mockamos as preferências e habilitamos SQLite FFI para que o teste
    // não dependa de plugins nativos nem de uma plataforma específica.
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('TelaBiblioteca exibe as 4 abas corretamente', (
    WidgetTester tester,
  ) async {
    // Constrói o widget dentro de um MaterialApp de teste
    await tester.pumpWidget(const MaterialApp(home: TelaBiblioteca()));

    // O cenário valida apenas as abas; um pump controlado evita depender do
    // indicador de carregamento e de toda a cadeia assíncrona da biblioteca.
    await tester.pump(const Duration(milliseconds: 100));

    // Verifica se as abas ("Todos", "PDFs", "EPUBs", "Notas") estão presentes na tela
    expect(find.text('Todos'), findsOneWidget);
    expect(find.text('PDFs'), findsOneWidget);
    expect(find.text('EPUBs'), findsOneWidget);
    expect(find.text('Notas'), findsOneWidget);
  });
}

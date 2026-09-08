import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/telas/tela_biblioteca.dart';

void main() {
  testWidgets('TelaBiblioteca exibe as 4 abas corretamente', (
    WidgetTester tester,
  ) async {
    // Constrói o widget dentro de um MaterialApp de teste
    await tester.pumpWidget(const MaterialApp(home: TelaBiblioteca()));

    // Aguarda o carregamento inicial assíncrono
    await tester.pumpAndSettle();

    // Verifica se as abas ("Todos", "PDFs", "EPUBs", "Notas") estão presentes na tela
    expect(find.text('Todos'), findsOneWidget);
    expect(find.text('PDFs'), findsOneWidget);
    expect(find.text('EPUBs'), findsOneWidget);
    expect(find.text('Notas'), findsOneWidget);
  });
}

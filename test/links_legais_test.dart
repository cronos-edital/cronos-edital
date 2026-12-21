import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/telas/tela_pagina_legal.dart';
import 'package:tracker_editais/widgets/links_legais.dart';

void main() {
  testWidgets('abre Privacidade e Termos como texto local, sem rede', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LinksLegais())),
    );

    await tester.tap(find.text('Privacidade'));
    await tester.pumpAndSettle();
    expect(find.text('Privacidade'), findsWidgets);
    expect(find.textContaining('não tem servidor'), findsOneWidget);
    expect(find.byType(TelaPaginaLegal), findsOneWidget);
    Navigator.of(tester.element(find.byType(TelaPaginaLegal))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Termos de uso'));
    await tester.pumpAndSettle();
    expect(find.textContaining('código aberto'), findsOneWidget);
  });
}

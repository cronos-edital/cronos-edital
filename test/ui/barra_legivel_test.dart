// Itens que ficam sobre a barra azul precisam continuar legíveis.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/app_theme.dart';
import 'package:tracker_editais/widgets/tela_inicial/selo_plano.dart';

import 'tema_realeza_test.dart' show contraste;

Color sobre(Color cor, Color fundo) => Color.alphaBlend(cor, fundo);

void main() {
  for (final (nome, tema) in [
    ('claro', AppTheme.light),
    ('escuro', AppTheme.dark),
  ]) {
    testWidgets('abas legíveis na barra, tema $nome', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: tema,
          home: DefaultTabController(
            length: 2,
            child: Scaffold(
              appBar: AppBar(
                bottom: const TabBar(
                  tabs: [
                    Tab(text: 'ativa'),
                    Tab(text: 'outra'),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final barra = tema.appBarTheme.backgroundColor!;
      for (final texto in ['ativa', 'outra']) {
        final cor = tester
            .renderObject<RenderParagraph>(find.text(texto))
            .text
            .style!
            .color!;
        expect(
          contraste(sobre(cor, barra), barra),
          greaterThanOrEqualTo(4.5),
          reason: texto,
        );
      }
    });

    testWidgets('selo Free legível na barra, tema $nome', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: tema,
          home: Scaffold(appBar: AppBar(actions: const [SeloPlano()])),
        ),
      );

      final cor = tester.widget<Text>(find.text('Free')).style!.color!;
      final barra = tema.appBarTheme.backgroundColor!;
      final fundo = sobre(cor.withValues(alpha: 0.12), barra);
      expect(contraste(sobre(cor, fundo), fundo), greaterThanOrEqualTo(4.5));
    });
  }
}

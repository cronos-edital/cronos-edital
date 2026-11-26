import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/app_theme.dart';

double contraste(Color a, Color b) {
  final l1 = a.computeLuminance(), l2 = b.computeLuminance();
  return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05);
}

void main() {
  for (final (nome, tema) in [
    ('claro', AppTheme.light),
    ('escuro', AppTheme.dark),
  ]) {
    test('texto legível no tema $nome', () {
      final c = tema.colorScheme;
      final fundo = tema.scaffoldBackgroundColor;
      final pares = {
        'texto no fundo': (c.onSurface, fundo),
        'texto no cartão': (c.onSurface, c.surface),
        'secundário no fundo': (c.onSurfaceVariant, fundo),
        'secundário no cartão': (c.onSurfaceVariant, c.surface),
        'botão': (c.onPrimary, c.primary),
        'selo': (c.onSecondary, c.secondary),
        'barra': (
          tema.appBarTheme.foregroundColor!,
          tema.appBarTheme.backgroundColor!,
        ),
      };
      pares.forEach(
        (par, cores) => expect(
          contraste(cores.$1, cores.$2),
          greaterThanOrEqualTo(4.5),
          reason: par,
        ),
      );
    });
  }

  test('usa as cores da proposta Realeza', () {
    expect(AppTheme.light.colorScheme.primary, const Color(0xFF1D4ED8));
    expect(AppTheme.light.scaffoldBackgroundColor, const Color(0xFFF3F6FC));
    expect(AppTheme.dark.scaffoldBackgroundColor, const Color(0xFF071030));
    expect(AppTheme.light.appBarTheme.backgroundColor, const Color(0xFF0B1F5C));
  });
}

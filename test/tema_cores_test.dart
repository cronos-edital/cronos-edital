import 'dart:io';

import 'package:cronos_edital/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _contraste(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final maior = la > lb ? la : lb;
  final menor = la > lb ? lb : la;
  return (maior + 0.05) / (menor + 0.05);
}

void main() {
  for (final entrada in {
    'claro': AppTheme.light,
    'escuro': AppTheme.dark,
  }.entries) {
    group('tema ${entrada.key}', () {
      final tema = entrada.value;
      final cores = tema.extension<CronosCores>()!;

      test('pares texto/fundo atendem contraste AA (4.5:1)', () {
        final pares = <String, List<Color>>{
          'texto sobre superficie': [
            tema.colorScheme.onSurface,
            tema.colorScheme.surface,
          ],
          'texto sobre fundo': [
            tema.colorScheme.onSurface,
            tema.scaffoldBackgroundColor,
          ],
          'onMarca sobre marca': [cores.onMarca, cores.marca],
          'onCabecalho sobre cabecalho': [cores.onCabecalho, cores.cabecalho],
          'realce sobre superficie': [cores.realce, tema.colorScheme.surface],
          'marca sobre superficie': [cores.marca, tema.colorScheme.surface],
          'onDestaque sobre destaque': [cores.onDestaque, cores.destaque],
          'onPrimary sobre primary': [
            tema.colorScheme.onPrimary,
            tema.colorScheme.primary,
          ],
        };
        pares.forEach((nome, par) {
          expect(
            _contraste(par[0], par[1]),
            greaterThanOrEqualTo(4.5),
            reason: nome,
          );
        });
      });

      test('cores de estado legiveis sobre a superficie (>= 3:1)', () {
        for (final c in [
          cores.sucesso,
          cores.alerta,
          cores.erro,
          cores.flashcard,
          cores.caderno,
          cores.simulado,
          cores.revisao,
        ]) {
          expect(
            _contraste(c, tema.colorScheme.surface),
            greaterThanOrEqualTo(3.0),
          );
        }
      });
    });
  }

  test('verde fixo legado #27ae60 nao volta a aparecer em lib/', () {
    final achados = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.readAsStringSync().toLowerCase().contains('27ae60')) {
        achados.add(f.path);
      }
    }
    expect(achados, isEmpty, reason: 'use context.cores.sucesso');
  });

  test(
    'cores decorativas fixas (azul/verde/vermelho/laranja/ambar) nao voltam',
    () {
      final proibidas = RegExp(
        r'Colors\.(blue|blueAccent|indigo|lightBlue|lightBlueAccent|green|'
        r'greenAccent|red|redAccent|orange|orangeAccent|deepOrange|amber|purple|'
        r'deepPurple|deepPurpleAccent|teal|blueGrey)\b',
      );
      final achados = <String>[];
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        if (f.path.endsWith('app_theme.dart')) continue;
        final texto = f.readAsStringSync();
        if (proibidas.hasMatch(texto)) achados.add(f.path);
      }
      expect(
        achados,
        isEmpty,
        reason: 'use context.cores.* (marca/sucesso/erro/alerta/destaque)',
      );
    },
  );

  test('tela de estudo de flashcards usa o tema (sem cor fixa)', () {
    final texto = File(
      'lib/telas/tela_estudo_flashcards.dart',
    ).readAsStringSync();
    expect(RegExp(r'Color\(0x').hasMatch(texto), isFalse);
    expect(RegExp(r'Colors\.white').hasMatch(texto), isFalse);
  });
}

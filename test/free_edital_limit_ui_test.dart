import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('cadastro manual de edital na tela inicial', () {
    late String telaInicialSource;

    setUpAll(() {
      telaInicialSource = File(
        'lib/telas/tela_inicial.dart',
      ).readAsStringSync();
    });

    test('nunca bloqueia o cadastro manual por cota -- sem paywall aqui', () {
      // Decisão de produto: cadastro manual de edital não é limitado, nem
      // pelo plano Free. Só o acesso ao catálogo Premium tem cota.
      expect(
        telaInicialSource,
        isNot(contains('PremiumGate.instance.canAddEdital')),
      );
      expect(telaInicialSource, isNot(contains('PaywallSheet')));
      expect(telaInicialSource, isNot(contains('freeEditalUsage')));
    });

    test('não permite abrir cadastro enquanto a contagem carrega', () {
      expect(telaInicialSource, contains('if (_carregando) return;'));
      expect(
        RegExp(
          r'onPressed:\s*_carregando\s*\?\s*null\s*:\s*\(\)\s*=>\s*_abrirCadastroEdital\(context\)',
        ).allMatches(telaInicialSource).length,
        2,
      );
    });
  });
}

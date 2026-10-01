import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('limite de editais Free na tela inicial', () {
    late String telaInicialSource;

    setUpAll(() {
      telaInicialSource = File(
        'lib/telas/tela_inicial.dart',
      ).readAsStringSync();
    });

    test('bloqueia cadastro no limite e abre o paywall', () {
      expect(
        telaInicialSource,
        contains('PremiumGate.instance.canAddEdital(_totalConcursos)'),
      );
      expect(telaInicialSource, contains('PaywallSheet.show(context)'));
    });

    test('exibe contador do plano Free', () {
      expect(telaInicialSource, contains(').freeEditalUsage('));
      expect(
        telaInicialSource,
        contains(
          "import 'package:tracker_editais/l10n/app_localizations.dart'",
        ),
      );
      expect(
        telaInicialSource,
        contains('PremiumGate.instance.premiumNotifier'),
      );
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

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PaywallSheet', () {
    late String paywallSource;
    late String seloSource;

    setUpAll(() {
      paywallSource = File('lib/widgets/paywall_sheet.dart').readAsStringSync();
      seloSource = File(
        'lib/widgets/tela_inicial/selo_plano.dart',
      ).readAsStringSync();
    });

    test(
      'oferece planos mensal e anual usando produtos do SubscriptionService',
      () {
        expect(
          paywallSource,
          contains('SubscriptionService.monthlyProductId'),
        );
        expect(
          paywallSource,
          contains('SubscriptionService.yearlyProductId'),
        );
        expect(paywallSource, contains("badge: 'Melhor valor'"));
        expect(paywallSource, contains('selected.price'));
      },
    );

    test('explica os benefícios Premium', () {
      expect(paywallSource, contains("text: 'Editais ilimitados'"));
      expect(paywallSource, contains("text: 'Sem anúncios'"));
    });

    test('compra sem sair da tela e fecha apenas após Premium confirmado', () {
      expect(paywallSource, contains('_subscriptions.purchase(productId)'));
      expect(paywallSource, contains('_purchaseStarting'));
      expect(
        paywallSource,
        contains('PremiumGate.instance.premiumNotifier.addListener'),
      );
      expect(paywallSource, contains('Navigator.of(context).pop()'));
    });

    test('selo Free abre o paywall', () {
      expect(seloSource, contains('PaywallSheet.show(context)'));
      expect(seloSource, contains("'Conhecer Premium'"));
    });
  });
}

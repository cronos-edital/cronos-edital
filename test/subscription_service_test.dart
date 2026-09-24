import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:tracker_editais/servicos/subscription_service.dart';

void main() {
  group('SubscriptionService', () {
    test('reconhece apenas os produtos mensal e anual', () {
      expect(
        SubscriptionService.isSubscriptionProductId('premium_monthly'),
        isTrue,
      );
      expect(
        SubscriptionService.isSubscriptionProductId('premium_yearly'),
        isTrue,
      );
      expect(
        SubscriptionService.isSubscriptionProductId('premium_lifetime'),
        isFalse,
      );
    });

    test('exige evidência de verificação antes de conceder entitlement', () {
      final validPurchase = PurchaseDetails(
        productID: SubscriptionService.monthlyProductId,
        verificationData: PurchaseVerificationData(
          localVerificationData: '',
          serverVerificationData: 'purchase-token',
          source: 'google_play',
        ),
        transactionDate: null,
        status: PurchaseStatus.purchased,
      );
      final invalidPurchase = PurchaseDetails(
        productID: SubscriptionService.yearlyProductId,
        verificationData: PurchaseVerificationData(
          localVerificationData: '',
          serverVerificationData: '',
          source: 'google_play',
        ),
        transactionDate: null,
        status: PurchaseStatus.restored,
      );

      expect(
        SubscriptionService.hasLocalPurchaseEvidence(validPurchase),
        isTrue,
      );
      expect(
        SubscriptionService.hasLocalPurchaseEvidence(invalidPurchase),
        isFalse,
      );
    });

    test('bootstrap inicializa restauração sem reintroduzir licença', () {
      final mainSource = File('lib/main.dart').readAsStringSync();
      final serviceSource = File(
        'lib/servicos/subscription_service.dart',
      ).readAsStringSync();

      expect(
        mainSource,
        contains('SubscriptionService.instance.initialize()'),
      );
      expect(serviceSource, contains('restorePurchases()'));
      expect(
        serviceSource,
        contains('PremiumGate.instance.setPremium(true)'),
      );
      expect(
        serviceSource,
        contains('PremiumGate.instance.setPremium(false)'),
      );
      expect(mainSource, isNot(contains('LicencaService')));
    });
  });
}

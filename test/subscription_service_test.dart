import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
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

    test('concede Premium somente para compra confirmada pelo Google Play', () {
      final genericPurchase = PurchaseDetails(
        productID: SubscriptionService.monthlyProductId,
        verificationData: PurchaseVerificationData(
          localVerificationData: '',
          serverVerificationData: 'purchase-token',
          source: 'google_play',
        ),
        transactionDate: null,
        status: PurchaseStatus.purchased,
      );
      final trustedPurchase = GooglePlayPurchaseDetails(
        productID: SubscriptionService.monthlyProductId,
        verificationData: PurchaseVerificationData(
          localVerificationData: '{"purchaseState":1}',
          serverVerificationData: 'purchase-token',
          source: 'google_play',
        ),
        transactionDate: '1',
        status: PurchaseStatus.purchased,
        billingClientPurchase: const PurchaseWrapper(
          orderId: 'order-1',
          packageName: 'com.cronosedital.app',
          purchaseTime: 1,
          purchaseToken: 'purchase-token',
          signature: 'signature',
          products: <String>[SubscriptionService.monthlyProductId],
          isAutoRenewing: true,
          originalJson: '{"purchaseState":1}',
          isAcknowledged: true,
          purchaseState: PurchaseStateWrapper.purchased,
        ),
      );

      expect(
        SubscriptionService.isTrustedGooglePlayPurchase(genericPurchase),
        isFalse,
      );
      expect(
        SubscriptionService.isTrustedGooglePlayPurchase(trustedPurchase),
        isTrue,
      );
    });

    test('bootstrap inicializa restauração sem reintroduzir licença', () {
      final mainSource = File('lib/main.dart').readAsStringSync();
      final serviceSource = File(
        'lib/servicos/subscription_service.dart',
      ).readAsStringSync();

      expect(mainSource, contains('SubscriptionService.instance.initialize()'));
      expect(serviceSource, contains('restorePurchases()'));
      expect(serviceSource, contains('PremiumGate.instance.setPremium(true)'));
      expect(serviceSource, contains('PremiumGate.instance.setPremium(false)'));
      expect(mainSource, isNot(contains('LicencaService')));
    });
  });
}

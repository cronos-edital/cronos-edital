import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import 'premium_gate.dart';

class SubscriptionService {
  SubscriptionService._();

  static final SubscriptionService instance = SubscriptionService._();

  static const String monthlyProductId = 'premium_monthly';
  static const String yearlyProductId = 'premium_yearly';
  static const Set<String> productIds = <String>{
    monthlyProductId,
    yearlyProductId,
  };

  final InAppPurchase _store = InAppPurchase.instance;

  final ValueNotifier<bool> loadingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<String?> errorNotifier = ValueNotifier<String?>(null);
  final ValueNotifier<List<ProductDetails>> productsNotifier =
      ValueNotifier<List<ProductDetails>>(<ProductDetails>[]);

  StreamSubscription<List<PurchaseDetails>>? _purchaseSubscription;
  bool _initialized = false;
  bool _storeAvailable = false;

  bool get isStoreAvailable => _storeAvailable;

  ProductDetails? productById(String productId) {
    for (final product in productsNotifier.value) {
      if (product.id == productId) return product;
    }
    return null;
  }

  Future<void> initialize() async {
    if (_initialized) return;

    _purchaseSubscription ??= _store.purchaseStream.listen(
      _handlePurchaseUpdates,
      onError: (Object error, StackTrace stackTrace) {
        errorNotifier.value = 'Falha ao receber atualizações de compra.';
        debugPrint('SubscriptionService purchaseStream: $error');
      },
    );

    try {
      _storeAvailable = await _store.isAvailable();
      if (!_storeAvailable) {
        errorNotifier.value = 'Google Play indisponível para compras.';
        return;
      }

      await loadProducts();
      await restorePurchases();
      _initialized = true;
    } catch (error, stackTrace) {
      errorNotifier.value = 'Não foi possível inicializar as assinaturas.';
      debugPrint('SubscriptionService.initialize: $error\n$stackTrace');
    }
  }

  Future<List<ProductDetails>> loadProducts() async {
    if (!_storeAvailable) return const <ProductDetails>[];

    loadingNotifier.value = true;
    errorNotifier.value = null;
    try {
      final response = await _store.queryProductDetails(productIds);
      if (response.error != null) {
        errorNotifier.value = 'Não foi possível consultar os planos Premium.';
      } else if (response.notFoundIDs.isNotEmpty) {
        errorNotifier.value =
            'Planos Premium não configurados: ${response.notFoundIDs.join(', ')}.';
      }

      final products = List<ProductDetails>.unmodifiable(
        response.productDetails.where(
          (product) => productIds.contains(product.id),
        ),
      );
      productsNotifier.value = products;
      return products;
    } finally {
      loadingNotifier.value = false;
    }
  }

  Future<bool> purchase(String productId) async {
    if (!productIds.contains(productId)) {
      throw ArgumentError.value(productId, 'productId', 'Plano desconhecido.');
    }
    if (!_storeAvailable) {
      errorNotifier.value = 'Google Play indisponível para compras.';
      return false;
    }

    final product = productById(productId);
    if (product == null) {
      errorNotifier.value = 'Plano Premium indisponível no Google Play.';
      return false;
    }

    errorNotifier.value = null;
    return _store.buyNonConsumable(
      purchaseParam: PurchaseParam(productDetails: product),
    );
  }

  Future<void> restorePurchases() async {
    if (!_storeAvailable) return;

    // Sem backend, Google Play Billing é a única fonte de entitlement aceita.
    // Falha de rede ou da loja mantém o app Free em vez de restaurar estado local.
    await PremiumGate.instance.setPremium(false);
    errorNotifier.value = null;

    try {
      await _store.restorePurchases();
    } catch (error, stackTrace) {
      errorNotifier.value = 'Não foi possível restaurar suas assinaturas.';
      debugPrint('SubscriptionService.restorePurchases: $error\n$stackTrace');
      rethrow;
    }
  }

  Future<void> _handlePurchaseUpdates(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      try {
        await _handlePurchase(purchase);
      } catch (error, stackTrace) {
        errorNotifier.value = 'Não foi possível processar uma compra.';
        debugPrint(
          'SubscriptionService purchase ${purchase.productID}: '
          '$error\n$stackTrace',
        );
      }
    }
  }

  Future<void> _handlePurchase(PurchaseDetails purchase) async {
    if (!productIds.contains(purchase.productID)) return;

    switch (purchase.status) {
      case PurchaseStatus.purchased:
      case PurchaseStatus.restored:
        if (isTrustedGooglePlayPurchase(purchase)) {
          await PremiumGate.instance.setPremium(true);
          errorNotifier.value = null;
        } else {
          errorNotifier.value =
              'A compra não pôde ser validada no dispositivo.';
        }
        break;
      case PurchaseStatus.error:
        errorNotifier.value = purchase.error?.message ?? 'Falha na compra.';
        break;
      case PurchaseStatus.canceled:
        errorNotifier.value = null;
        break;
      case PurchaseStatus.pending:
        break;
    }

    if (purchase.pendingCompletePurchase) {
      await _store.completePurchase(purchase);
    }
  }

  @visibleForTesting
  static bool isSubscriptionProductId(String productId) {
    return productIds.contains(productId);
  }

  @visibleForTesting
  static bool isTrustedGooglePlayPurchase(PurchaseDetails purchase) {
    if (!productIds.contains(purchase.productID) ||
        (purchase.status != PurchaseStatus.purchased &&
            purchase.status != PurchaseStatus.restored) ||
        purchase is! GooglePlayPurchaseDetails) {
      return false;
    }

    final billingPurchase = purchase.billingClientPurchase;
    return billingPurchase.packageName == 'com.cronosedital.app' &&
        billingPurchase.purchaseState == PurchaseStateWrapper.purchased &&
        billingPurchase.products.contains(purchase.productID) &&
        billingPurchase.purchaseToken.isNotEmpty &&
        billingPurchase.signature.isNotEmpty;
  }

  @visibleForTesting
  Future<void> resetForTests() async {
    await _purchaseSubscription?.cancel();
    _purchaseSubscription = null;
    _initialized = false;
    _storeAvailable = false;
    productsNotifier.value = <ProductDetails>[];
    loadingNotifier.value = false;
    errorNotifier.value = null;
  }
}

import 'package:flutter/foundation.dart';

class PremiumGate {
  PremiumGate._();

  static final PremiumGate instance = PremiumGate._();

  static const int freeEditalLimit = 3;
  final ValueNotifier<bool> premiumNotifier = ValueNotifier<bool>(false);

  bool _initialized = false;

  bool get currentValue => premiumNotifier.value;

  Future<void> initialize() async {
    if (_initialized) return;

    // O estado local nunca autoriza Premium. Só uma atualização corrente do
    // Google Play Billing pode chamar setPremium(true) nesta sessão.
    premiumNotifier.value = false;
    _initialized = true;
  }

  Future<bool> isPremium() async {
    await initialize();
    return premiumNotifier.value;
  }

  Future<void> setPremium(bool value) async {
    await initialize();
    premiumNotifier.value = value;
  }

  bool canAddEdital(int currentCount) {
    return premiumNotifier.value || currentCount < freeEditalLimit;
  }

  @visibleForTesting
  void resetForTests() {
    _initialized = false;
    premiumNotifier.value = false;
  }
}

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PremiumGate {
  PremiumGate._();

  static final PremiumGate instance = PremiumGate._();

  static const int freeEditalLimit = 3;
  static const String _premiumStorageKey = 'ct_premium_ativo';

  final ValueNotifier<bool> premiumNotifier = ValueNotifier<bool>(false);

  SharedPreferences? _preferences;
  bool _initialized = false;

  bool get currentValue => premiumNotifier.value;

  Future<void> initialize() async {
    if (_initialized) return;

    final preferences = _preferences ??= await SharedPreferences.getInstance();
    premiumNotifier.value = preferences.getBool(_premiumStorageKey) ?? false;
    _initialized = true;
  }

  Future<bool> isPremium() async {
    await initialize();
    return premiumNotifier.value;
  }

  Future<void> setPremium(bool value) async {
    await initialize();
    await _preferences!.setBool(_premiumStorageKey, value);
    premiumNotifier.value = value;
  }

  bool canAddEdital(int currentCount) {
    return premiumNotifier.value || currentCount < freeEditalLimit;
  }

  @visibleForTesting
  void resetForTests() {
    _preferences = null;
    _initialized = false;
    premiumNotifier.value = false;
  }
}

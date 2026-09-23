import 'package:flutter/foundation.dart';

class AdsConsentService {
  AdsConsentService._();

  static final AdsConsentService instance = AdsConsentService._();

  final ValueNotifier<bool> canRequestAdsNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> privacyOptionsRequiredNotifier =
      ValueNotifier<bool>(false);

  bool get isSupportedPlatform => false;

  bool get canRequestAds => canRequestAdsNotifier.value;

  Future<void> gatherConsent() async {}

  Future<void> showPrivacyOptions() async {}

  @visibleForTesting
  void setStateForTests({bool? canRequestAds, bool? privacyOptionsRequired}) {
    if (canRequestAds != null) {
      canRequestAdsNotifier.value = canRequestAds;
    }
    if (privacyOptionsRequired != null) {
      privacyOptionsRequiredNotifier.value = privacyOptionsRequired;
    }
  }

  @visibleForTesting
  void resetForTests() {
    canRequestAdsNotifier.value = false;
    privacyOptionsRequiredNotifier.value = false;
  }
}

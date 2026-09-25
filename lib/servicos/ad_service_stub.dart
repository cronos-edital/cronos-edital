class AdService {
  AdService._();

  static final AdService instance = AdService._();

  bool get isSupportedPlatform => false;

  bool get isInitialized => false;

  bool get canRequestAds => false;

  Future<void> initialize() async {}

  Future<void> loadInterstitial() async {}

  Future<void> showInterstitialIfEligible() async {}
}

class AdService {
  AdService._();

  static final AdService instance = AdService._();

  bool get isSupportedPlatform => false;

  bool get isInitialized => false;

  Future<void> initialize() async {}
}

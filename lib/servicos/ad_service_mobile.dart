import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ads_consent_service.dart';

class AdService {
  AdService._();

  static final AdService instance = AdService._();

  Future<void>? _initializationFuture;
  bool _initialized = false;

  bool get isSupportedPlatform => Platform.isAndroid;

  bool get isInitialized => _initialized;

  bool get canRequestAds =>
      _initialized && AdsConsentService.instance.canRequestAds;

  Future<void> initialize() {
    if (!isSupportedPlatform || _initialized) return Future<void>.value();

    return _initializationFuture ??= _initializeInternal();
  }

  Future<void> _initializeInternal() async {
    try {
      await AdsConsentService.instance.gatherConsent();
      await MobileAds.instance.initialize();
      _initialized = true;
    } catch (error, stackTrace) {
      _initializationFuture = null;
      debugPrint('[AdService] Falha ao inicializar Google Mobile Ads: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }
}

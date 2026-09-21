import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class AdService {
  AdService._();

  static final AdService instance = AdService._();

  Future<InitializationStatus>? _initializationFuture;
  bool _initialized = false;

  bool get isSupportedPlatform => Platform.isAndroid;

  bool get isInitialized => _initialized;

  Future<void> initialize() async {
    if (!isSupportedPlatform || _initialized) return;

    try {
      _initializationFuture ??= MobileAds.instance.initialize();
      await _initializationFuture;
      _initialized = true;
    } catch (error, stackTrace) {
      _initializationFuture = null;
      debugPrint('[AdService] Falha ao inicializar Google Mobile Ads: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }
}

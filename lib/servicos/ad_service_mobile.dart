import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ads_consent_service.dart';
import 'admob_ad_unit_ids.dart';
import 'premium_gate.dart';

class AdService {
  AdService._();

  static final AdService instance = AdService._();

  static const Duration _interstitialResumeGuard = Duration(seconds: 2);

  Future<void>? _initializationFuture;
  Future<void>? _interstitialLoadFuture;
  InterstitialAd? _interstitialAd;
  DateTime? _lastInterstitialClosedAt;
  bool _initialized = false;
  bool _interstitialShowing = false;
  bool _eligibilityListenersRegistered = false;

  bool get isSupportedPlatform => Platform.isAndroid;

  bool get isInitialized => _initialized;

  bool get canRequestAds =>
      _initialized && AdsConsentService.instance.canRequestAds;

  bool get _canUseInterstitial =>
      canRequestAds && !PremiumGate.instance.currentValue;

  bool get _isInsideResumeGuard {
    final closedAt = _lastInterstitialClosedAt;
    return closedAt != null &&
        DateTime.now().difference(closedAt) < _interstitialResumeGuard;
  }

  Future<void> initialize() {
    if (!isSupportedPlatform || _initialized) return Future<void>.value();

    return _initializationFuture ??= _initializeInternal();
  }

  Future<void> _initializeInternal() async {
    try {
      await AdsConsentService.instance.gatherConsent();
      await MobileAds.instance.initialize();
      _initialized = true;
      _registerEligibilityListeners();
      await _ensureInterstitialLoaded();
    } catch (error, stackTrace) {
      _initializationFuture = null;
      debugPrint('[AdService] Falha ao inicializar Google Mobile Ads: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  void _registerEligibilityListeners() {
    if (_eligibilityListenersRegistered) return;
    _eligibilityListenersRegistered = true;
    AdsConsentService.instance.canRequestAdsNotifier.addListener(
      _onAdEligibilityChanged,
    );
    PremiumGate.instance.premiumNotifier.addListener(_onAdEligibilityChanged);
  }

  void _onAdEligibilityChanged() {
    if (!_canUseInterstitial) {
      _disposeLoadedInterstitial();
      return;
    }

    unawaited(_ensureInterstitialLoaded());
  }

  Future<void> loadInterstitial() async {
    await initialize();
    await _ensureInterstitialLoaded();
  }

  Future<void> _ensureInterstitialLoaded() {
    if (!_canUseInterstitial || _interstitialAd != null) {
      return Future<void>.value();
    }

    return _interstitialLoadFuture ??= _loadInterstitialInternal().whenComplete(
      () => _interstitialLoadFuture = null,
    );
  }

  Future<void> _loadInterstitialInternal() async {
    final adUnitId = AdMobAdUnitIds.androidInterstitialAdUnitId;
    if (adUnitId == null) {
      debugPrint(
        '[AdService] ADMOB_INTERSTITIAL_AD_UNIT_ID nao configurado para release.',
      );
      return;
    }

    final completer = Completer<void>();

    try {
      InterstitialAd.load(
        adUnitId: adUnitId,
        request: const AdRequest(),
        adLoadCallback: InterstitialAdLoadCallback(
          onAdLoaded: (ad) {
            if (!_canUseInterstitial) {
              ad.dispose();
            } else {
              _interstitialAd?.dispose();
              _interstitialAd = ad;
            }
            if (!completer.isCompleted) completer.complete();
          },
          onAdFailedToLoad: (error) {
            debugPrint(
              '[AdService] Falha ao carregar interstitial '
              '(${error.code}): ${error.message}',
            );
            if (!completer.isCompleted) completer.complete();
          },
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('[AdService] Erro ao carregar interstitial: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!completer.isCompleted) completer.complete();
    }

    await completer.future;
  }

  Future<void> showInterstitialIfEligible() async {
    await initialize();

    if (!_canUseInterstitial || _interstitialShowing || _isInsideResumeGuard) {
      return;
    }

    await _ensureInterstitialLoaded();

    if (!_canUseInterstitial || _interstitialShowing || _isInsideResumeGuard) {
      return;
    }

    final ad = _interstitialAd;
    if (ad == null) return;

    _interstitialAd = null;
    _interstitialShowing = true;
    ad.fullScreenContentCallback = FullScreenContentCallback<InterstitialAd>(
      onAdDismissedFullScreenContent: _onInterstitialClosed,
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint(
          '[AdService] Falha ao exibir interstitial '
          '(${error.code}): ${error.message}',
        );
        _onInterstitialClosed(ad);
      },
    );

    try {
      await ad.show();
    } catch (error, stackTrace) {
      debugPrint('[AdService] Erro ao exibir interstitial: $error');
      debugPrintStack(stackTrace: stackTrace);
      _onInterstitialClosed(ad);
    }
  }

  void _onInterstitialClosed(InterstitialAd ad) {
    ad.dispose();
    _lastInterstitialClosedAt = DateTime.now();
    _interstitialShowing = false;
    if (_canUseInterstitial) {
      unawaited(_ensureInterstitialLoaded());
    }
  }

  void _disposeLoadedInterstitial() {
    _interstitialAd?.dispose();
    _interstitialAd = null;
  }
}

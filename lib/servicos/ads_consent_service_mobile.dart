import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class AdsConsentService {
  AdsConsentService._();

  static final AdsConsentService instance = AdsConsentService._();

  static const bool _debugEea = bool.fromEnvironment('ADMOB_UMP_DEBUG_EEA');
  static const String _testDeviceId = String.fromEnvironment(
    'ADMOB_UMP_TEST_DEVICE_ID',
  );

  final ValueNotifier<bool> canRequestAdsNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> privacyOptionsRequiredNotifier =
      ValueNotifier<bool>(false);

  Future<void>? _gatherFuture;

  bool get isSupportedPlatform => Platform.isAndroid;

  bool get canRequestAds => canRequestAdsNotifier.value;

  Future<void> gatherConsent() {
    if (!isSupportedPlatform) return Future<void>.value();

    return _gatherFuture ??= _gatherConsentOnce().whenComplete(() {
      _gatherFuture = null;
    });
  }

  Future<void> _gatherConsentOnce() async {
    final updated = await _requestConsentInfoUpdate();
    await _refreshConsentState();

    if (!updated) return;

    await _loadAndShowConsentFormIfRequired();
    await _refreshConsentState();
  }

  Future<bool> _requestConsentInfoUpdate() async {
    final completer = Completer<bool>();

    try {
      ConsentInformation.instance.requestConsentInfoUpdate(
        _buildRequestParameters(),
        () {
          if (!completer.isCompleted) completer.complete(true);
        },
        (error) {
          debugPrint(
            '[AdsConsentService] Falha ao atualizar consentimento '
            '(${error.errorCode}): ${error.message}',
          );
          if (!completer.isCompleted) completer.complete(false);
        },
      );
    } catch (error, stackTrace) {
      debugPrint(
        '[AdsConsentService] Erro ao solicitar atualização de consentimento: '
        '$error',
      );
      debugPrintStack(stackTrace: stackTrace);
      if (!completer.isCompleted) completer.complete(false);
    }

    return completer.future;
  }

  ConsentRequestParameters _buildRequestParameters() {
    ConsentDebugSettings? debugSettings;
    final testDeviceId = _testDeviceId.trim();

    if (!kReleaseMode && _debugEea && testDeviceId.isNotEmpty) {
      debugSettings = ConsentDebugSettings(
        debugGeography: DebugGeography.debugGeographyEea,
        testIdentifiers: <String>[testDeviceId],
      );
    }

    return ConsentRequestParameters(consentDebugSettings: debugSettings);
  }

  Future<void> _loadAndShowConsentFormIfRequired() async {
    final dismissed = Completer<void>();

    try {
      await ConsentForm.loadAndShowConsentFormIfRequired((formError) {
        if (formError != null) {
          debugPrint(
            '[AdsConsentService] Falha no formulário de consentimento '
            '(${formError.errorCode}): ${formError.message}',
          );
        }
        if (!dismissed.isCompleted) dismissed.complete();
      });
      await dismissed.future;
    } catch (error, stackTrace) {
      debugPrint(
        '[AdsConsentService] Erro ao carregar formulário de consentimento: '
        '$error',
      );
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> _refreshConsentState() async {
    try {
      canRequestAdsNotifier.value = await ConsentInformation.instance
          .canRequestAds();
    } catch (error, stackTrace) {
      canRequestAdsNotifier.value = false;
      debugPrint(
        '[AdsConsentService] Falha ao consultar permissão para anúncios: '
        '$error',
      );
      debugPrintStack(stackTrace: stackTrace);
    }

    try {
      final status = await ConsentInformation.instance
          .getPrivacyOptionsRequirementStatus();
      privacyOptionsRequiredNotifier.value =
          status == PrivacyOptionsRequirementStatus.required;
    } catch (error, stackTrace) {
      privacyOptionsRequiredNotifier.value = false;
      debugPrint(
        '[AdsConsentService] Falha ao consultar opções de privacidade: $error',
      );
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> showPrivacyOptions() async {
    if (!isSupportedPlatform) return;

    final dismissed = Completer<void>();
    try {
      await ConsentForm.showPrivacyOptionsForm((formError) {
        if (formError != null) {
          debugPrint(
            '[AdsConsentService] Falha ao abrir opções de privacidade '
            '(${formError.errorCode}): ${formError.message}',
          );
        }
        if (!dismissed.isCompleted) dismissed.complete();
      });
      await dismissed.future;
    } catch (error, stackTrace) {
      debugPrint(
        '[AdsConsentService] Erro ao abrir opções de privacidade: $error',
      );
      debugPrintStack(stackTrace: stackTrace);
    }

    await _refreshConsentState();
  }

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
    _gatherFuture = null;
    canRequestAdsNotifier.value = false;
    privacyOptionsRequiredNotifier.value = false;
  }
}

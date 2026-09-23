import 'package:flutter/foundation.dart';

import 'admob_test_ids.dart';

class AdMobAdUnitIds {
  const AdMobAdUnitIds._();

  static const String _androidReleaseBannerAdUnitId = String.fromEnvironment(
    'ADMOB_BANNER_AD_UNIT_ID',
  );

  static String? get androidBannerAdUnitId {
    if (!kReleaseMode) {
      return AdMobTestIds.androidBannerAdUnitId;
    }

    final adUnitId = _androidReleaseBannerAdUnitId.trim();
    return adUnitId.isEmpty ? null : adUnitId;
  }
}

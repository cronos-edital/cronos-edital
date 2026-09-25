import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/servicos/ad_service.dart';
import 'package:tracker_editais/servicos/admob_ad_unit_ids.dart';
import 'package:tracker_editais/servicos/admob_test_ids.dart';

void main() {
  test('mantem IDs oficiais de teste do AdMob para Android', () {
    expect(AdMobTestIds.androidAppId, 'ca-app-pub-3940256099942544~3347511713');
    expect(
      AdMobTestIds.androidBannerAdUnitId,
      'ca-app-pub-3940256099942544/6300978111',
    );
    expect(
      AdMobTestIds.androidInterstitialAdUnitId,
      'ca-app-pub-3940256099942544/1033173712',
    );
    expect(
      AdMobAdUnitIds.androidInterstitialAdUnitId,
      AdMobTestIds.androidInterstitialAdUnitId,
    );
  });

  test('AdService ignora plataformas sem suporte sem lançar erro', () async {
    if (Platform.isAndroid) return;

    expect(AdService.instance.isSupportedPlatform, isFalse);
    await AdService.instance.initialize();
    await AdService.instance.loadInterstitial();
    await AdService.instance.showInterstitialIfEligible();
    expect(AdService.instance.isInitialized, isFalse);
  });

  test('AndroidManifest usa placeholder para o App ID do AdMob', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();

    expect(
      manifest,
      contains('android:name="com.google.android.gms.ads.APPLICATION_ID"'),
    );
    expect(manifest, contains('android:value="\${ADMOB_APP_ID}"'));
  });

  test('Gradle usa ID de teste no debug e exige ID real no release', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();

    expect(gradle, contains(AdMobTestIds.androidAppId));
    expect(gradle, contains('projectOrEnvironmentValue("ADMOB_APP_ID")'));
    expect(gradle, contains('check(!releaseAdMobAppId.isNullOrBlank())'));
    expect(
      gradle,
      contains('manifestPlaceholders["ADMOB_APP_ID"] = releaseAdMobAppId'),
    );
  });

  test('pipeline de release recebe IDs AdMob de vars ou secrets', () {
    const path = '.github/workflows/release.yml';
    final workflow = File(path).readAsStringSync();

    expect(
      workflow,
      contains(r'vars.ADMOB_APP_ID || secrets.ADMOB_APP_ID'),
      reason: path,
    );
    expect(
      workflow,
      contains(
        r'vars.ADMOB_BANNER_AD_UNIT_ID || secrets.ADMOB_BANNER_AD_UNIT_ID',
      ),
      reason: path,
    );
    expect(
      workflow,
      contains(
        r'vars.ADMOB_INTERSTITIAL_AD_UNIT_ID || secrets.ADMOB_INTERSTITIAL_AD_UNIT_ID',
      ),
      reason: path,
    );
    expect(
      workflow,
      contains('--dart-define=ADMOB_BANNER_AD_UNIT_ID='),
      reason: path,
    );
    expect(
      workflow,
      contains('--dart-define=ADMOB_INTERSTITIAL_AD_UNIT_ID='),
      reason: path,
    );
  });
}

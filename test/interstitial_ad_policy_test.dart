import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/widgets/interstitial_ad_host.dart';

void main() {
  group('interstitial AdMob', () {
    late String adServiceSource;
    late String hostSource;
    late String mainSource;

    setUpAll(() {
      adServiceSource = File(
        'lib/servicos/ad_service_mobile.dart',
      ).readAsStringSync();
      hostSource = File(
        'lib/widgets/interstitial_ad_host.dart',
      ).readAsStringSync();
      mainSource = File('lib/main.dart').readAsStringSync();
    });

    test('carrega somente com consentimento e usuario Free', () {
      expect(
        adServiceSource,
        contains('AdsConsentService.instance.canRequestAds'),
      );
      expect(
        adServiceSource,
        contains('!PremiumGate.instance.currentValue'),
      );
      expect(adServiceSource, contains('InterstitialAd.load('));
    });

    test('recarrega depois que o anuncio fecha ou falha ao exibir', () {
      expect(
        adServiceSource,
        contains('FullScreenContentCallback<InterstitialAd>'),
      );
      expect(
        adServiceSource,
        contains('onAdDismissedFullScreenContent: _onInterstitialClosed'),
      );
      expect(
        adServiceSource,
        contains('onAdFailedToShowFullScreenContent:'),
      );
      expect(
        adServiceSource,
        contains('unawaited(_ensureInterstitialLoaded())'),
      );
    });

    test('host aguarda 800ms e reage ao resume', () {
      expect(hostSource, contains('Duration(milliseconds: 800)'));
      expect(hostSource, contains('with WidgetsBindingObserver'));
      expect(hostSource, contains('AppLifecycleState.resumed'));
      expect(
        hostSource,
        contains('AdService.instance.showInterstitialIfEligible()'),
      );
      expect(mainSource, contains('InterstitialAdHost('));
    });

    testWidgets('host preserva o conteudo da aplicacao', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: InterstitialAdHost(
            child: Scaffold(body: Text('conteudo')),
          ),
        ),
      );

      expect(find.text('conteudo'), findsOneWidget);
      await tester.pump(InterstitialAdHost.presentationDelay);
      expect(find.text('conteudo'), findsOneWidget);
    });
  });
}

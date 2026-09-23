import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker_editais/servicos/ads_consent_service.dart';
import 'package:tracker_editais/servicos/premium_gate.dart';
import 'package:tracker_editais/widgets/banner_ad_host.dart';
import 'package:tracker_editais/widgets/banner_ad_widget.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    PremiumGate.instance.resetForTests();
    AdsConsentService.instance.resetForTests();
  });

  test('consentimento bloqueia anuncios ate o SDK liberar requests', () {
    expect(AdsConsentService.instance.canRequestAds, isFalse);

    AdsConsentService.instance.setStateForTests(canRequestAds: true);

    expect(AdsConsentService.instance.canRequestAds, isTrue);
  });

  testWidgets('banner reage quando consentimento passa a permitir anuncios', (
    tester,
  ) async {
    await PremiumGate.instance.initialize();

    await tester.pumpWidget(
      const MaterialApp(
        home: BannerAdHost(child: Scaffold(body: Text('conteudo'))),
      ),
    );

    expect(find.byType(BannerAdWidget), findsNothing);

    AdsConsentService.instance.setStateForTests(canRequestAds: true);
    await tester.pump();

    expect(find.byType(BannerAdWidget), findsOneWidget);
  });

  testWidgets('opcoes de privacidade aparecem quando UMP exige', (
    tester,
  ) async {
    await PremiumGate.instance.initialize();
    AdsConsentService.instance.setStateForTests(privacyOptionsRequired: true);

    await tester.pumpWidget(
      const MaterialApp(
        home: BannerAdHost(child: Scaffold(body: Text('conteudo'))),
      ),
    );

    expect(find.text('Privacidade dos anúncios'), findsOneWidget);
  });

  testWidgets('opcoes de privacidade ficam ocultas quando nao exigidas', (
    tester,
  ) async {
    await PremiumGate.instance.initialize();

    await tester.pumpWidget(
      const MaterialApp(
        home: BannerAdHost(child: Scaffold(body: Text('conteudo'))),
      ),
    );

    expect(find.text('Privacidade dos anúncios'), findsNothing);
  });

  test(
    'AdService exige estado de consentimento antes de solicitar anuncios',
    () {
      final source = File(
        'lib/servicos/ad_service_mobile.dart',
      ).readAsStringSync();

      expect(
        source,
        contains('await AdsConsentService.instance.gatherConsent()'),
      );
      expect(source, contains('AdsConsentService.instance.canRequestAds'));
    },
  );

  test(
    'integracao UMP atualiza status, mostra formulario e permite reabrir',
    () {
      final source = File(
        'lib/servicos/ads_consent_service_mobile.dart',
      ).readAsStringSync();

      expect(source, contains('requestConsentInfoUpdate'));
      expect(source, contains('loadAndShowConsentFormIfRequired'));
      expect(source, contains('canRequestAds()'));
      expect(source, contains('getPrivacyOptionsRequirementStatus'));
      expect(source, contains('showPrivacyOptionsForm'));
    },
  );
}

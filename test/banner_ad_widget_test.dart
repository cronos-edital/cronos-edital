import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker_editais/servicos/ads_consent_service.dart';
import 'package:tracker_editais/servicos/admob_ad_unit_ids.dart';
import 'package:tracker_editais/servicos/admob_test_ids.dart';
import 'package:tracker_editais/servicos/premium_gate.dart';
import 'package:tracker_editais/widgets/banner_ad_host.dart';
import 'package:tracker_editais/widgets/banner_ad_widget.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    PremiumGate.instance.resetForTests();
    AdsConsentService.instance.resetForTests();
  });

  test('usa ID oficial de teste fora de release', () {
    expect(
      AdMobAdUnitIds.androidBannerAdUnitId,
      AdMobTestIds.androidBannerAdUnitId,
    );
  });

  testWidgets('host inclui banner para usuario free com consentimento', (
    tester,
  ) async {
    await PremiumGate.instance.initialize();
    AdsConsentService.instance.setStateForTests(canRequestAds: true);

    await tester.pumpWidget(
      const MaterialApp(
        home: BannerAdHost(child: Scaffold(body: Text('conteudo'))),
      ),
    );

    expect(find.byType(BannerAdWidget), findsOneWidget);
  });

  testWidgets('host remove banner para usuario premium', (tester) async {
    await PremiumGate.instance.setPremium(true);
    AdsConsentService.instance.setStateForTests(canRequestAds: true);

    await tester.pumpWidget(
      const MaterialApp(
        home: BannerAdHost(child: Scaffold(body: Text('conteudo'))),
      ),
    );

    expect(find.byType(BannerAdWidget), findsNothing);
  });

  testWidgets('banner nao reserva espaco antes de carregar', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(bottomNavigationBar: BannerAdWidget())),
    );
    await tester.pump();

    final size = tester.getSize(find.byType(BannerAdWidget));
    expect(size.height, 0);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:tracker_editais/servicos/premium_gate.dart';
import 'package:tracker_editais/servicos/subscription_service.dart';
import 'package:tracker_editais/widgets/paywall_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final servico = SubscriptionService.instance;

  Future<void> abrir(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: PaywallSheet())),
    );
    await tester.pump();
  }

  tearDown(() {
    servico.productsNotifier.value = const [];
    servico.errorNotifier.value = null;
    servico.loadingNotifier.value = false;
  });

  testWidgets('loja indisponível oculta compra e destaca licença', (
    tester,
  ) async {
    servico.errorNotifier.value = 'Google Play indisponível para compras.';
    await abrir(tester);

    expect(find.byKey(const Key('paywall_sem_play')), findsOneWidget);
    expect(find.textContaining('Assinar'), findsNothing);
    expect(find.text('Restaurar compras'), findsNothing);
    expect(find.text('Plano indisponível'), findsNothing);
    expect(
      find.widgetWithText(FilledButton, 'Ativar licença offline'),
      findsOneWidget,
    );
    expect(PremiumGate.instance.currentValue, isFalse);
  });

  testWidgets('produtos não encontrados na loja ocultam compra', (
    tester,
  ) async {
    servico.productsNotifier.value = const [];
    servico.loadingNotifier.value = false;
    await abrir(tester);

    expect(find.byKey(const Key('paywall_sem_play')), findsOneWidget);
    expect(find.textContaining('Assinar'), findsNothing);
    expect(
      find.widgetWithText(FilledButton, 'Ativar licença offline'),
      findsOneWidget,
    );
    expect(PremiumGate.instance.currentValue, isFalse);
  });

  testWidgets('produtos encontrados mantêm oferta de compra', (tester) async {
    servico.productsNotifier.value = [
      ProductDetails(
        id: SubscriptionService.yearlyProductId,
        title: 'Anual',
        description: 'Anual',
        price: r'R$ 99,90',
        rawPrice: 99.9,
        currencyCode: 'BRL',
      ),
    ];
    await abrir(tester);

    expect(find.byKey(const Key('paywall_sem_play')), findsNothing);
    expect(find.textContaining('Assinar por'), findsOneWidget);
    expect(
      find.widgetWithText(TextButton, 'Ativar licença offline'),
      findsOneWidget,
    );
  });
}

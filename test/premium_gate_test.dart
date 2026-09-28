import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker_editais/servicos/premium_gate.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    PremiumGate.instance.resetForTests();
  });

  test('usuario inicia como free por padrao', () async {
    expect(await PremiumGate.instance.isPremium(), isFalse);
  });

  test('setPremium atualiza cache e estado reativo', () async {
    var notificacoes = 0;
    void listener() => notificacoes++;

    PremiumGate.instance.premiumNotifier.addListener(listener);
    addTearDown(
      () => PremiumGate.instance.premiumNotifier.removeListener(listener),
    );

    await PremiumGate.instance.setPremium(true);

    expect(PremiumGate.instance.currentValue, isTrue);
    expect(await PremiumGate.instance.isPremium(), isTrue);
    expect(notificacoes, 1);
  });

  test('Premium não é restaurado de estado local', () async {
    await PremiumGate.instance.setPremium(true);
    PremiumGate.instance.resetForTests();

    expect(await PremiumGate.instance.isPremium(), isFalse);
  });

  test('usuario free respeita limite de tres editais', () async {
    await PremiumGate.instance.initialize();

    expect(PremiumGate.instance.canAddEdital(2), isTrue);
    expect(PremiumGate.instance.canAddEdital(3), isFalse);
  });

  test('usuario premium nao possui limite de editais', () async {
    await PremiumGate.instance.setPremium(true);

    expect(PremiumGate.instance.canAddEdital(3), isTrue);
    expect(PremiumGate.instance.canAddEdital(100), isTrue);
  });
}

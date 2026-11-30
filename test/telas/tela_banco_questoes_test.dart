import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/servicos/premium_gate.dart';
import 'package:tracker_editais/telas/tela_banco_questoes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await PremiumGate.instance.setPremium(false);
  });

  tearDown(() => PremiumGate.instance.setPremium(false));

  testWidgets('sem Premium bloqueia e libera ao ativar sem reabrir a tela', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: TelaBancoQuestoes()));
    await tester.pump();

    expect(
      find.text('O Banco de Questões é um recurso Premium.'),
      findsOneWidget,
    );

    await tester.runAsync(() => PremiumGate.instance.setPremium(true));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();

    expect(
      find.text('O Banco de Questões é um recurso Premium.'),
      findsNothing,
    );
    expect(find.text('Banco de Questões'), findsWidgets);
  });
}

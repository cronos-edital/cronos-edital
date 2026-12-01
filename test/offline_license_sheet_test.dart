import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker_editais/servicos/offline_license.dart';
import 'package:tracker_editais/servicos/premium_gate.dart';
import 'package:tracker_editais/widgets/offline_license_sheet.dart';

void main() {
  final algorithm = Ed25519();
  late SimpleKeyPair chaves;
  late OfflineLicenseService servico;

  Future<String> assinar(Map<String, Object> dados) async {
    final payload = utf8.encode(jsonEncode(dados));
    final assinatura = await algorithm.sign(payload, keyPair: chaves);
    return '${base64UrlEncode(payload).replaceAll('=', '')}.'
        '${base64UrlEncode(assinatura.bytes).replaceAll('=', '')}';
  }

  Future<void> abrir(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => OfflineLicenseSheet(service: servico),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
  }

  Future<void> ativar(WidgetTester tester, String licenca) async {
    await tester.enterText(find.byType(TextField), licenca);
    await tester.runAsync(() async {
      await tester.tap(find.widgetWithText(FilledButton, 'Ativar'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'ct_offline_license_device_code': 'DEVICE-1',
    });
    chaves = await algorithm.newKeyPair();
    servico = OfflineLicenseService(
      verifier: OfflineLicenseVerifier(
        publicKey: await chaves.extractPublicKey(),
      ),
    );
    await PremiumGate.instance.setPremium(false);
  });

  testWidgets('licença inválida mostra erro e não libera Premium', (
    tester,
  ) async {
    await abrir(tester);
    expect(find.text('DEVICE-1'), findsOneWidget);

    await ativar(tester, 'nao-e-licenca');

    expect(
      find.text('Licença inválida, expirada ou de outro dispositivo.'),
      findsOneWidget,
    );
    expect(PremiumGate.instance.currentValue, isFalse);
  });

  testWidgets('licença de outro dispositivo não libera Premium', (
    tester,
  ) async {
    final licenca = await tester.runAsync(
      () => assinar(<String, Object>{
        'deviceCode': 'OUTRO',
        'expiresAt': DateTime.utc(2099).toIso8601String(),
        'products': <String>['premium_yearly'],
      }),
    );
    await abrir(tester);

    await ativar(tester, licenca!);

    expect(
      find.text('Licença inválida, expirada ou de outro dispositivo.'),
      findsOneWidget,
    );
    expect(PremiumGate.instance.currentValue, isFalse);
  });

  testWidgets('licença válida libera Premium e fecha a folha', (tester) async {
    final licenca = await tester.runAsync(
      () => assinar(<String, Object>{
        'deviceCode': 'DEVICE-1',
        'expiresAt': DateTime.utc(2099).toIso8601String(),
        'products': <String>['premium_yearly'],
      }),
    );
    await abrir(tester);

    await ativar(tester, licenca!);

    expect(PremiumGate.instance.currentValue, isTrue);
    expect(find.byType(OfflineLicenseSheet), findsNothing);
  });
}

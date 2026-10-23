import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/db/app_storage.dart';
import 'package:tracker_editais/servicos/premium_gate.dart';
import 'package:tracker_editais/telas/tela_editais_premium.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  testWidgets('catálogo legado em cache é listado sem permitir instalação', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'premium_catalogo_cache': jsonEncode({
        'editais': [
          {
            'id': 'edital-legado-41',
            'titulo': 'Edital legado',
            'arquivo': 'arquivos/edital.json',
            'imagem': 'https://cronoseditais.vercel.app/capa.png',
          },
        ],
      }),
      'premium_catalogo_cache_signed': true,
    });
    PremiumGate.instance.premiumNotifier.value = true;
    await tester.runAsync(() => AppStorage.getInstance());

    await tester.pumpWidget(const MaterialApp(home: TelaEditaisPremium()));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Edital legado'), findsWidgets);
    expect(find.byType(Image), findsNothing);
    final blocked = find.widgetWithText(
      OutlinedButton,
      'Aguardando catálogo assinado',
    );
    expect(blocked, findsOneWidget);
    expect(tester.widget<OutlinedButton>(blocked).onPressed, isNull);
    expect(find.text('Instalar'), findsNothing);
  });
}

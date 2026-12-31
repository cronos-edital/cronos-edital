import 'dart:convert';

import 'package:cronos_edital/db/app_storage.dart';
import 'package:cronos_edital/telas/tela_inicial.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// PNG 1x1 válido.
const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

Future<void> _comDesktop(
  WidgetTester tester,
  List<Map<String, dynamic>> c,
  Future<void> Function() verificar,
) async {
  try {
    await _abrir(tester, c);
    await verificar();
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

Future<void> _abrir(WidgetTester tester, List<Map<String, dynamic>> c) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  await tester.runAsync(() async {
    final s = await AppStorage.getInstance();
    await s.setString('ct_concursos', jsonEncode(c));
  });
  await tester.pumpWidget(const MaterialApp(home: TelaInicialMobile()));
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('computador: tabela mostra o logo do órgão', (tester) async {
    await _comDesktop(
      tester,
      [
        {
          'id': 'c1',
          'nome': 'BNB',
          'logoBase64': 'data:image/png;base64,$_png',
        },
      ],
      () async {
        expect(find.byType(DataTable), findsOneWidget);
        expect(find.byType(Image), findsOneWidget);
      },
    );
  });

  testWidgets('computador: sem logo mostra o ícone padrão do órgão', (
    tester,
  ) async {
    await _comDesktop(
      tester,
      [
        {'id': 'c1', 'nome': 'Sem logo'},
      ],
      () async {
        expect(find.byType(Image), findsNothing);
        expect(find.byIcon(Icons.account_balance), findsWidgets);
      },
    );
  });
}

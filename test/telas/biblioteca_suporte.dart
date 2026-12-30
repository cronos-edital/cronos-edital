import 'dart:convert';

import 'package:cronos_edital/db/app_storage.dart';
import 'package:cronos_edital/servicos/recursos_service.dart';
import 'package:cronos_edital/telas/tela_biblioteca.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../sync/fonte_falsa.dart';

/// Armazenamento e fonte de documentos falsa do teste em andamento.
late AppStorage armazenamento;
late FonteDocumentosFalsa fonte;

/// Preparo comum: banco em memória, armazenamento novo e fonte falsa.
/// Chame dentro de `main()`.
void configurarBiblioteca() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    armazenamento = await AppStorage.getInstance();
    fonte = FonteDocumentosFalsa();
    RecursosService.fonteDocumentos = fonte;
  });
  tearDown(() => RecursosService.fonteDocumentos = null);
}

Future<void> semear(
  WidgetTester tester, {
  List<Map<String, dynamic>> pastas = const [],
  List<Map<String, dynamic>> recursos = const [],
}) async {
  // Dentro de testWidgets o relógio é falso: o SQLite real roda em runAsync.
  await tester.runAsync(() async {
    await armazenamento.setString('ct_pastas_biblioteca', jsonEncode(pastas));
    await armazenamento.setString('ct_recursos', jsonEncode(recursos));
  });
}

Map<String, dynamic> pdf(
  String id,
  String nome, {
  String? pasta,
  String? uri,
}) => {
  'id': id,
  'nome': nome,
  'tipo': 'pdf',
  'origem': 'arquivo',
  'caminhoLocal': uri ?? '/tmp/$nome',
  'tamanhoBytes': 100,
  'materiaIds': <String>[],
  'topicoIds': <String>[],
  'pastaId': ?pasta,
};

Future<void> abrirBiblioteca(WidgetTester tester) async {
  tester.view.physicalSize = const Size(500, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(home: TelaBiblioteca()));
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 300)),
  );
  await tester.pump(const Duration(milliseconds: 100));
}

/// Menu do botão "+" (o ancestral do botão flutuante).
PopupMenuButton<String> menuAdicionar(WidgetTester tester) =>
    tester.widget<PopupMenuButton<String>>(
      find.ancestor(
        of: find.byType(FloatingActionButton),
        matching: find.byType(PopupMenuButton<String>),
      ),
    );

/// Menu do primeiro cartão de item.
PopupMenuButton<String> menuDoItem(WidgetTester tester) =>
    tester.widget<PopupMenuButton<String>>(
      find.byType(PopupMenuButton<String>).first,
    );

/// Deixa as operações de banco terminarem: cada passo assíncrono precisa de
/// tempo real (runAsync) e de um pump para continuar no relógio falso.
Future<void> esperar(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

List<dynamic> recursosSalvos() =>
    jsonDecode(armazenamento.getString('ct_recursos') ?? '[]') as List;

import 'dart:convert';

import 'package:cronos_edital/db/app_storage.dart';
import 'package:cronos_edital/servicos/fonte_documentos.dart';
import 'package:cronos_edital/servicos/recursos_service.dart';
import 'package:cronos_edital/telas/tela_biblioteca.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../sync/fonte_falsa.dart';

late AppStorage _s;
late FonteDocumentosFalsa _fonte;

Future<void> _semear(
  WidgetTester tester, {
  List<Map<String, dynamic>> pastas = const [],
  List<Map<String, dynamic>> recursos = const [],
}) async {
  // Dentro de testWidgets o relógio é falso: o SQLite real roda em runAsync.
  await tester.runAsync(() async {
    await _s.setString('ct_pastas_biblioteca', jsonEncode(pastas));
    await _s.setString('ct_recursos', jsonEncode(recursos));
  });
}

Map<String, dynamic> _pdf(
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

Future<void> _abrir(WidgetTester tester) async {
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
PopupMenuButton<String> _menuAdicionar(WidgetTester tester) =>
    tester.widget<PopupMenuButton<String>>(
      find.ancestor(
        of: find.byType(FloatingActionButton),
        matching: find.byType(PopupMenuButton<String>),
      ),
    );

/// Menu do primeiro cartão de item.
PopupMenuButton<String> _menuDoItem(WidgetTester tester) =>
    tester.widget<PopupMenuButton<String>>(
      find.byType(PopupMenuButton<String>).first,
    );

Future<void> _esperar(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 250)),
  );
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _s = await AppStorage.getInstance();
    _fonte = FonteDocumentosFalsa();
    RecursosService.fonteDocumentos = _fonte;
  });
  tearDown(() => RecursosService.fonteDocumentos = null);

  testWidgets('navega por pastas e subpastas com caminho no topo', (
    tester,
  ) async {
    await _semear(
      tester,
      pastas: [
        {'id': 'p1', 'nome': 'Direito'},
        {'id': 'p2', 'nome': 'Constitucional', 'paiId': 'p1'},
      ],
      recursos: [
        _pdf('r1', 'Raiz.pdf'),
        _pdf('r2', 'Dentro.pdf', pasta: 'p1'),
        _pdf('r3', 'Fundo.pdf', pasta: 'p2'),
      ],
    );
    await _abrir(tester);

    expect(find.text('Direito'), findsOneWidget);
    expect(find.text('Raiz.pdf'), findsOneWidget);
    expect(find.text('Dentro.pdf'), findsNothing);

    await tester.tap(find.text('Direito'));
    await _esperar(tester);
    expect(find.text('Dentro.pdf'), findsOneWidget);
    expect(find.text('Constitucional'), findsOneWidget);
    expect(find.text('Raiz.pdf'), findsNothing);

    await tester.tap(find.text('Constitucional'));
    await _esperar(tester);
    expect(find.text('Fundo.pdf'), findsOneWidget);
    expect(find.byKey(const Key('caminho-pastas')), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('caminho-pastas')),
        matching: find.text('Biblioteca'),
      ),
    );
    await _esperar(tester);
    expect(find.text('Raiz.pdf'), findsOneWidget);
    expect(find.text('Fundo.pdf'), findsNothing);
  });

  testWidgets('a busca encontra itens em qualquer pasta', (tester) async {
    await _semear(
      tester,
      pastas: [
        {'id': 'p1', 'nome': 'Direito'},
      ],
      recursos: [_pdf('r2', 'Dentro.pdf', pasta: 'p1')],
    );
    await _abrir(tester);
    await tester.enterText(find.byType(TextField).first, 'Dentro');
    await _esperar(tester);
    expect(find.text('Dentro.pdf'), findsOneWidget);
  });

  testWidgets('pasta com pai inexistente aparece na raiz', (tester) async {
    await _semear(
      tester,
      pastas: [
        {'id': 'p9', 'nome': 'Órfã', 'paiId': 'sumiu'},
      ],
    );
    await _abrir(tester);
    expect(find.text('Órfã'), findsOneWidget);
  });

  testWidgets('importar documento já existente avisa e não cria outro item', (
    tester,
  ) async {
    await _semear(
      tester,
      recursos: [_pdf('r1', 'Resumo.pdf', uri: 'content://docs/a/1')],
    );
    _fonte.proximaEscolha = [
      const DocumentoApontado(
        uri: 'content://docs/a/1',
        nome: 'Resumo.pdf',
        tamanho: 100,
      ),
    ];
    await _abrir(tester);

    _menuAdicionar(tester).onSelected!('pdf');
    await _esperar(tester);

    expect(find.textContaining('já está na Biblioteca'), findsOneWidget);
    expect(find.text('Abrir o existente'), findsOneWidget);
    expect(find.text('Cancelar'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await _esperar(tester);
    expect(jsonDecode(_s.getString('ct_recursos')!) as List, hasLength(1));
    expect(_fonte.liberados, isEmpty);
  });

  testWidgets('abrir item apontado usa o apontamento, sem copiar', (
    tester,
  ) async {
    _fonte.por('content://docs/a/1', 'Resumo.pdf', [1, 2, 3]);
    await _semear(
      tester,
      recursos: [_pdf('r1', 'Resumo.pdf', uri: 'content://docs/a/1')],
    );
    await _abrir(tester);
    _menuDoItem(tester).onSelected!('abrir');
    await _esperar(tester);
    expect(_fonte.abertos, ['content://docs/a/1']);
  });

  testWidgets('item apontado cujo arquivo sumiu oferece reapontar', (
    tester,
  ) async {
    await _semear(
      tester,
      recursos: [_pdf('r1', 'Resumo.pdf', uri: 'content://docs/a/1')],
    );
    _fonte.proximaEscolha = [
      const DocumentoApontado(
        uri: 'content://novo',
        nome: 'Resumo.pdf',
        tamanho: 100,
      ),
    ];
    await _abrir(tester);
    _menuDoItem(tester).onSelected!('abrir');
    await _esperar(tester);
    expect(find.textContaining('não encontrado'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Reapontar'));
    await _esperar(tester);
    await _esperar(tester);
    final r = (jsonDecode(_s.getString('ct_recursos')!) as List).single as Map;
    expect(r['caminhoLocal'], 'content://novo');
  });
}

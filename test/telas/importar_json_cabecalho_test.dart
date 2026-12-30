import 'dart:convert';
import 'dart:io';

import 'package:cronos_edital/db/app_storage.dart';
import 'package:cronos_edital/servicos/cabecalho_edital_json.dart';
import 'package:cronos_edital/telas/tela_cadastro_edital.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

String _fixture() =>
    File('test/fixtures/edital_bnb_cargo1.json').readAsStringSync();

/// `testWidgets` que roda com a plataforma simulada e a restaura no fim
/// (o Flutter exige a variável limpa antes de verificar invariantes).
void Function(String, Future<void> Function(WidgetTester), {bool? skip})
_testeNa(TargetPlatform plataforma) =>
    (descricao, corpo, {skip}) => testWidgets(descricao, (tester) async {
      debugDefaultTargetPlatformOverride = plataforma;
      try {
        await corpo(tester);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }, skip: skip);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CabecalhoEditalJson', () {
    test('lê orgao, banca, cargo e salario do JSON', () {
      final c = CabecalhoEditalJson.doJson(jsonDecode(_fixture()));
      expect(c.nome, 'Banco do Nordeste do Brasil S.A. (BNB)');
      expect(c.banca, 'Cebraspe');
      expect(
        c.cargo,
        startsWith('Especialista Técnico – Analista de Sistemas'),
      );
      expect(c.salario, 'R\$ 6.269,76');
    });

    test('aceita sinônimos e ignora lista/ausência', () {
      expect(
        CabecalhoEditalJson.doJson({'nome': 'X', 'instituicao': 'Y'}).nome,
        'X',
      );
      expect(CabecalhoEditalJson.doJson({'concurso': 'C'}).nome, 'C');
      expect(CabecalhoEditalJson.doJson({'orgao': 'O'}).banca, isNull);
      expect(CabecalhoEditalJson.doJson(<dynamic>[]).nome, isNull);
      expect(CabecalhoEditalJson.doJson({'salario': 3000}).salario, '3000');
    });
  });

  group('tela de cadastro (celular)', () {
    final testWidgets = _testeNa(TargetPlatform.android);

    setUpAll(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await AppStorage.getInstance();
    });

    Future<void> abrir(WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 1800));
      await tester.pumpWidget(const MaterialApp(home: TelaCadastroEdital()));
      await tester.pump(const Duration(milliseconds: 200));
    }

    Future<void> escolherImportar(WidgetTester tester) async {
      await tester.tap(find.text('Importar de um arquivo JSON'));
      await tester.pump(const Duration(milliseconds: 400));
    }

    TextField campo(WidgetTester tester, String rotulo) => tester
        .widgetList<TextField>(find.byType(TextField))
        .firstWhere((t) => (t.decoration?.labelText ?? '').startsWith(rotulo));

    /// Cola o JSON como o usuário faria (o campo dispara onChanged).
    Future<void> colar(WidgetTester tester, String json) async {
      final f = campo(tester, 'JSON das matérias');
      f.controller!.text = json;
      f.onChanged!(json);
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('importa matérias, tópicos e subtópicos do formato Cargo 1', (
      tester,
    ) async {
      await abrir(tester);
      await escolherImportar(tester);
      await colar(tester, _fixture());
      expect(
        find.textContaining('8 matéria(s) • 125 tópico(s) • 20 subtópico(s)'),
        findsOneWidget,
      );
    });

    testWidgets('preenche nome, banca, cargo e salário vindos do JSON', (
      tester,
    ) async {
      await abrir(tester);
      await escolherImportar(tester);
      await colar(tester, _fixture());
      expect(
        campo(tester, 'Nome').controller!.text,
        'Banco do Nordeste do Brasil S.A. (BNB)',
      );
      expect(campo(tester, 'Banca').controller!.text, 'Cebraspe');
      expect(
        campo(tester, 'Cargo').controller!.text,
        contains('Analista de Sistemas'),
      );
      expect(campo(tester, 'Valor').controller!.text, 'R\$ 6.269,76');
    });

    testWidgets('não sobrescreve o que o usuário já digitou', (tester) async {
      await abrir(tester);
      await escolherImportar(tester);
      campo(tester, 'Nome').controller!.text = 'Meu nome';
      await colar(tester, _fixture());
      expect(campo(tester, 'Nome').controller!.text, 'Meu nome');
      expect(campo(tester, 'Banca').controller!.text, 'Cebraspe');
    });

    SwitchListTile modoPreEdital(WidgetTester tester) =>
        tester.widget<SwitchListTile>(
          find.widgetWithText(
            SwitchListTile,
            'Modo Pré-Edital',
            skipOffstage: false,
          ),
        );

    testWidgets(
      'eventos já passados: cadastra automaticamente como Pré-Edital',
      (tester) async {
        await abrir(tester);
        await escolherImportar(tester);
        expect(modoPreEdital(tester).value, isFalse);
        await colar(tester, _fixture()); // prova em 2022
        expect(modoPreEdital(tester).value, isTrue);
        expect(
          find.byKey(const Key('aviso-modo-auto'), skipOffstage: false),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'prova futura: preenche a data da prova e não marca Pré-Edital',
      (tester) async {
        final ano = DateTime.now().year + 1;
        await abrir(tester);
        await escolherImportar(tester);
        await colar(
          tester,
          jsonEncode({
            'materias': [
              {
                'nome': 'Português',
                'topicos': ['Crase'],
              },
            ],
            'eventos': [
              {'tipo': 'prova', 'data': '$ano-03-14'},
            ],
          }),
        );
        expect(modoPreEdital(tester).value, isFalse);
        expect(
          find.text('Data da Prova: $ano-03-14', skipOffstage: false),
          findsOneWidget,
        );
      },
    );

    testWidgets('começa perguntando como cadastrar, sem campo de JSON antes', (
      tester,
    ) async {
      await abrir(tester);
      expect(find.text('Como você quer cadastrar?'), findsOneWidget);
      expect(find.text('Importar de um arquivo JSON'), findsOneWidget);
      expect(find.text('Digitar manualmente'), findsOneWidget);
      expect(
        find.widgetWithText(TextFormField, 'JSON das matérias/tópicos'),
        findsNothing,
      );
    });

    testWidgets('digitar manualmente pula a etapa de importação', (
      tester,
    ) async {
      await abrir(tester);
      await tester.tap(find.text('Digitar manualmente'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Informações gerais'), findsOneWidget);
      expect(find.text('Importar edital'), findsNothing);
      expect(
        find.widgetWithText(TextFormField, 'JSON das matérias/tópicos'),
        findsNothing,
      );
    });

    testWidgets('escolher importar mostra a etapa de importação', (
      tester,
    ) async {
      await abrir(tester);
      await escolherImportar(tester);
      expect(find.text('Importar edital'), findsOneWidget);
    });
  });

  group('tela de cadastro (computador)', () {
    final testWidgets = _testeNa(TargetPlatform.linux);

    testWidgets('JSON só aparece depois de escolher importar', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 1400));
      await tester.pumpWidget(const MaterialApp(home: TelaCadastroEdital()));
      await tester.pump(const Duration(milliseconds: 200));
      final json = find.widgetWithText(
        TextFormField,
        'JSON das matérias/tópicos',
      );
      expect(json, findsNothing);
      await tester.tap(find.text('Importar de um arquivo JSON'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(json, findsOneWidget);
      await tester.tap(find.text('Digitar manualmente'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(json, findsNothing);
    });
  });
}

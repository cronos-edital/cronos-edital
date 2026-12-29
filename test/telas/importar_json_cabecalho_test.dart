import 'dart:convert';
import 'dart:io';

import 'package:cronos_edital/db/app_storage.dart';
import 'package:cronos_edital/servicos/cabecalho_edital_json.dart';
import 'package:cronos_edital/telas/tela_cadastro_edital.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

String _fixture() =>
    File('test/fixtures/edital_bnb_cargo1.json').readAsStringSync();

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

  group('tela de cadastro', () {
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
      campo(tester, 'Nome').controller!.text = 'Meu nome';
      await colar(tester, _fixture());
      expect(campo(tester, 'Nome').controller!.text, 'Meu nome');
      expect(campo(tester, 'Banca').controller!.text, 'Cebraspe');
    });
  });
}

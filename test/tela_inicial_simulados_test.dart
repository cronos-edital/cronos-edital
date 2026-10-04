import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/telas/tela_inicial.dart';
import 'package:tracker_editais/servicos/notificacoes_editais_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  testWidgets(
    'a tela inicial expõe um atalho para todos os simulados agrupados por edital',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'ct_concursos': jsonEncode([
          {'id': 'edital-1', 'titulo': 'Edital A', 'nome': 'Edital A'},
          {'id': 'edital-2', 'titulo': 'Edital B', 'nome': 'Edital B'},
        ]),
        'ct_simulados': jsonEncode([
          {
            'id': 'sim-1',
            'concursoId': 'edital-1',
            'nome': 'Simulado 1',
            'pct': 80,
            'criadoEm': '2024-01-10',
          },
          {
            'id': 'sim-2',
            'concursoId': 'edital-1',
            'nome': 'Simulado 2',
            'pct': 72,
            'criadoEm': '2024-01-15',
          },
          {
            'id': 'sim-3',
            'concursoId': 'edital-2',
            'nome': 'Simulado B',
            'pct': 65,
            'criadoEm': '2024-01-22',
          },
        ]),
        'ct_materias': jsonEncode([]),
        'ct_sessoes': jsonEncode([]),
        'ct_questoes': jsonEncode([]),
      });

      await tester.pumpWidget(const MaterialApp(home: TelaInicialMobile()));
      await tester.pump(const Duration(seconds: 2));

      expect(find.byTooltip('Todos os simulados'), findsOneWidget);
      expect(find.text('Todos os simulados'), findsOneWidget);
    },
  );

  testWidgets(
    'a tela inicial mostra a entrada de entregas de editais com contador',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'ct_concursos': jsonEncode([]),
        'ct_materias': jsonEncode([]),
        'ct_sessoes': jsonEncode([]),
        'ct_questoes': jsonEncode([]),
      });
      await tester.pumpWidget(const MaterialApp(home: TelaInicialMobile()));
      await tester.pump(const Duration(seconds: 2));
      expect(find.byTooltip('Entregas de editais'), findsOneWidget);

      NotificacoesEditaisService.instance.naoLidas.value = 3;
      await tester.pump();
      expect(find.text('3'), findsOneWidget);
      NotificacoesEditaisService.instance.naoLidas.value = 0;
      await tester.pump();
      expect(find.text('3'), findsNothing);
    },
  );
}

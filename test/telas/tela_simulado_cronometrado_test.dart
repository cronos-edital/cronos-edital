import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker_editais/domain/models/concurso.dart';
import 'package:tracker_editais/domain/models/materia.dart';
import 'package:tracker_editais/domain/models/simulado.dart';
import 'package:tracker_editais/modelos/questao.dart';
import 'package:tracker_editais/servicos/banco_questoes_service.dart';
import 'package:tracker_editais/servicos/premium_gate.dart';
import 'package:tracker_editais/telas/tela_simulado_cronometrado.dart';

class _BancoFalso extends BancoQuestoesService {
  _BancoFalso(this.questoes);

  final List<Questao> questoes;

  @override
  Future<List<Questao>> listarQuestoes({
    FiltroQuestoes filtro = const FiltroQuestoes(),
  }) async => questoes;

  @override
  Future<List<String>> valoresDistintos(String coluna) async => const ['FGV'];
}

void main() {
  const concurso = Concurso(id: 'c1', nome: 'Concurso');
  const materia = Materia(id: 'm1', concursoId: 'c1', nome: 'Português');
  final questoes = [
    for (var i = 0; i < 2; i++)
      Questao(
        id: 'q$i',
        banca: 'FGV',
        materia: 'portugues',
        enunciado: 'Enunciado $i',
        alternativas: const ['Certo', 'Errado'],
        gabarito: 0,
      ),
  ];

  late List<Simulado> salvos;
  late DateTime agora;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    salvos = [];
    agora = DateTime(2026, 11, 9, 10);
    await PremiumGate.instance.setPremium(true);
  });

  tearDown(() => PremiumGate.instance.setPremium(false));

  Future<void> abrir(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TelaSimuladoCronometrado(
          concurso: concurso,
          materias: const [materia],
          servico: _BancoFalso(questoes),
          salvar: (simulado) async => salvos.add(simulado),
          agora: () => agora,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  // Durante a prova o cronômetro periódico impede o pumpAndSettle.
  Future<void> assentar(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> configurar(WidgetTester tester, {required int questoes}) async {
    for (var i = 0; i < questoes; i++) {
      await tester.tap(find.byKey(const Key('simulado_mais_m1')));
      await tester.pump();
    }
    await tester.enterText(find.byKey(const Key('simulado_minutos')), '1');
    await tester.pump();
    await tester.tap(find.byKey(const Key('simulado_iniciar')));
    await tester.pump();
  }

  testWidgets('faz a prova, entrega e grava o simulado', (tester) async {
    await abrir(tester);
    expect(find.text('2 disponível(is) no banco'), findsOneWidget);

    await configurar(tester, questoes: 2);
    expect(find.text('01:00'), findsOneWidget);

    await tester.tap(find.text('A) Certo'));
    await tester.pump();
    await tester.tap(find.text('Próxima'));
    await tester.pump();
    await tester.tap(find.text('B) Errado'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Entregar'));
    await assentar(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Entregar').last);
    await assentar(tester);

    expect(find.byKey(const Key('simulado_nota')), findsOneWidget);
    expect(find.text('50.0%'), findsNWidgets(2));
    expect(salvos.single.notaGeral, 50.0);
    expect(salvos.single.notasPorMateria, {'m1': 50.0});
    expect(salvos.single.concursoId, 'c1');
  });

  testWidgets('pedido acima do banco não deixa iniciar', (tester) async {
    await abrir(tester);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const Key('simulado_mais_m1')));
      await tester.pump();
    }

    expect(find.text('Só 2 no banco'), findsOneWidget);
    final botao = tester.widget<ButtonStyleButton>(
      find.byKey(const Key('simulado_iniciar')),
    );
    expect(botao.onPressed, isNull);
  });

  testWidgets('tempo esgotado entrega sozinho', (tester) async {
    await abrir(tester);
    await configurar(tester, questoes: 1);

    agora = agora.add(const Duration(minutes: 1, seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await assentar(tester);

    expect(find.byKey(const Key('simulado_nota')), findsOneWidget);
    expect(salvos.single.notaGeral, 0);
    expect(salvos.single.extras['tempoUsadoSegundos'], 60);
  });

  testWidgets('sem Premium mostra bloqueio', (tester) async {
    await PremiumGate.instance.setPremium(false);
    await abrir(tester);

    expect(
      find.text('O simulado cronometrado é um recurso Premium.'),
      findsOneWidget,
    );
  });
}

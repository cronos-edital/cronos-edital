import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:cronos_edital/cronometro_screen.dart';
import 'package:cronos_edital/desktop/componentes_desktop.dart';
import 'package:cronos_edital/domain/models/concurso.dart';
import 'package:cronos_edital/main.dart';
import 'package:cronos_edital/telas/tela_agenda.dart';
import 'package:cronos_edital/telas/tela_cadastro_edital.dart';
import 'package:cronos_edital/telas/tela_caderno_erros.dart';
import 'package:cronos_edital/telas/tela_cronograma.dart';
import 'package:cronos_edital/telas/tela_desempenho_banca.dart';
import 'package:cronos_edital/telas/tela_eventos_concurso.dart';
import 'package:cronos_edital/telas/tela_historico.dart';
import 'package:cronos_edital/telas/tela_metas.dart';
import 'package:cronos_edital/telas/tela_preferencias_notificacoes.dart';
import 'package:cronos_edital/telas/tela_revisoes.dart';
import 'package:cronos_edital/telas/tela_sobre.dart';
import 'package:cronos_edital/telas/tela_banco_questoes.dart';
import 'package:cronos_edital/telas/tela_biblioteca.dart';
import 'package:cronos_edital/telas/tela_dashboard_simulados.dart';
import 'package:cronos_edital/telas/tela_estudo_flashcards.dart';
import 'package:cronos_edital/telas/tela_flashcards.dart';
import 'package:cronos_edital/telas/tela_gerenciar_flashcards.dart';
import 'package:cronos_edital/telas/tela_materias_agrupadas.dart';
import 'package:cronos_edital/telas/tela_simulado_cronometrado.dart';
import 'package:cronos_edital/telas/tela_simulados.dart';

const _plataforma = TargetPlatformVariant({TargetPlatform.linux});

const _concurso = {'id': 'e1', 'nome': 'Edital A', 'titulo': 'Edital A'};

const _card = {
  'id': 'c1',
  'concursoId': 'e1',
  'deckId': 'd1',
  'type': 'flip',
  'front': 'Pergunta um',
  'back': 'Resposta um',
};

/// O banco FFI responde fora do relógio falso dos testes.
Future<void> _assentar(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _abrir(WidgetTester tester, Widget tela) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    'ct_concursos': jsonEncode([_concurso]),
    'ct_materias': jsonEncode([
      {'id': 'm1', 'concursoId': 'e1', 'nome': 'Português', 'ordem': 1},
    ]),
    'ct_topicos': jsonEncode([
      {'id': 't1', 'materiaId': 'm1', 'nome': 'Crase'},
    ]),
    'ct_revisoes': jsonEncode([
      {'id': 'r1', 'topicoId': 't1', 'data': '2020-01-01', 'concluida': false},
    ]),
    'ct_flashcard_decks': jsonEncode([
      {'id': 'd1', 'concursoId': 'e1', 'nome': 'Baralho Um'},
    ]),
    'ct_flashcards': jsonEncode([_card]),
    'ct_simulados': jsonEncode([
      {
        'id': 's1',
        'concursoId': 'e1',
        'nome': 'Simulado Um',
        'pct': 80,
        'criadoEm': '2026-01-10',
      },
    ]),
  });
  await tester.pumpWidget(const CronosEditalApp());
  await _assentar(tester);
  final navegador = tester.state<NavigatorState>(find.byType(Navigator).last);
  navegador.push(MaterialPageRoute<void>(builder: (_) => tela));
  await _assentar(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  setUpAll(() async {
    PackageInfo.setMockInitialValues(
      appName: 'Cronos Edital',
      packageName: 'com.cronosedital.app',
      version: '1.3.0',
      buildNumber: '223',
      buildSignature: '',
    );
    final pasta = await Directory.systemTemp.createTemp('cronos_telas_');
    addTearDown(() => pasta.delete(recursive: true));
    await databaseFactory.setDatabasesPath(pasta.path);
  });

  final concurso = Concurso.fromJson(Map<String, dynamic>.from(_concurso));
  final telas = <String, Widget Function()>{
    'agenda': () => const TelaAgenda(),
    'matérias': () => const TelaMateriasAgrupadas(),
    'questões': () => const TelaBancoQuestoes(),
    'biblioteca': () => const TelaBiblioteca(),
    'flashcards': () => const TelaFlashcardsMobile(concurso: _concurso),
    'gerenciar cards': () =>
        const TelaGerenciarFlashcards(deckId: 'd1', nomeBaralho: 'Um'),
    'estudo de cards': () => const TelaEstudoFlashcards(
      concursoId: 'e1',
      cards: [_card],
      titulo: 'Um',
    ),
    'simulados': () => TelaSimulados(concurso: concurso),
    'progresso de simulados': () =>
        TelaDashboardSimulados(concurso: concurso.toJson()),
    'simulado cronometrado': () =>
        TelaSimuladoCronometrado(concurso: concurso, materias: const []),
    'cronômetro': () => const CronometroScreen(),
    'cronograma': () => const TelaCronograma(concurso: _concurso),
    'revisões': () => const TelaRevisoes(concurso: _concurso),
    'histórico': () => const TelaHistorico(concurso: _concurso),
    'caderno de erros': () =>
        const TelaCadernoErros(concursoId: 'e1', nomeConcurso: 'Edital A'),
    'desempenho por banca': () => const TelaDesempenhoBanca(),
    'eventos': () =>
        const TelaEventosConcurso(concursoId: 'e1', nomeConcurso: 'Edital A'),
    'metas': () => const TelaMetas(),
    'cadastro de edital': () => TelaCadastroEdital(),
    'notificações': () => const TelaPreferenciasNotificacoes(),
    'sobre': () => const TelaSobre(),
  };

  for (final entrada in telas.entries) {
    testWidgets('${entrada.key} desenha no computador sem estourar', (
      tester,
    ) async {
      await _abrir(tester, entrada.value());

      expect(tester.takeException(), isNull);
    }, variant: _plataforma);
  }

  testWidgets('agenda troca para o mês em grade com painel do dia', (
    tester,
  ) async {
    await _abrir(tester, const TelaAgenda());
    await tester.tap(find.text('Mês'));
    await _assentar(tester);

    expect(find.byType(DoisPaineis), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: _plataforma);

  testWidgets('no estudo, espaço vira o card', (tester) async {
    await _abrir(
      tester,
      const TelaEstudoFlashcards(
        concursoId: 'e1',
        cards: [_card],
        titulo: 'Um',
      ),
    );
    expect(find.text('Fácil'), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await _assentar(tester);

    expect(find.text('Fácil'), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: _plataforma);

  testWidgets('no cronômetro, espaço inicia a contagem', (tester) async {
    await _abrir(tester, const CronometroScreen());
    expect(find.byIcon(Icons.pause), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();

    expect(find.byIcon(Icons.pause), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
  }, variant: _plataforma);

  testWidgets(
    'cadastro mostra o formulário inteiro, sem passo a passo',
    (tester) async {
      await _abrir(tester, TelaCadastroEdital());

      expect(find.byType(Stepper), findsNothing);
      expect(find.text('Informações gerais'), findsOneWidget);
      expect(find.text('Como cadastrar'), findsOneWidget);
      expect(find.text('Importar edital'), findsNothing);
      await tester.tap(find.text('Importar de um arquivo JSON'));
      await _assentar(tester);
      expect(find.text('Importar edital'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, 'Tribunal X');
      await tester.pump();
      expect(find.text('Nome: Tribunal X'), findsOneWidget);
    },
    variant: _plataforma,
  );

  testWidgets('revisões aparecem em três colunas e abrem as ações', (
    tester,
  ) async {
    await _abrir(tester, const TelaRevisoes(concurso: _concurso));

    expect(find.text('Atrasadas (1)'), findsOneWidget);
    expect(find.text('Hoje (0)'), findsOneWidget);
    await tester.tap(find.text('Crase'));
    await _assentar(tester);
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Revisei'), findsOneWidget);
  }, variant: _plataforma);
}

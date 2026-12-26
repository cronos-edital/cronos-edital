import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cronos_edital/domain/models/sessao_foco.dart';
import 'package:cronos_edital/servicos/focus_notification_gateway.dart';
import 'package:cronos_edital/servicos/sessao_foco_controller.dart';
import 'package:cronos_edital/servicos/sessao_foco_repository.dart';
import 'package:cronos_edital/widgets/sessao_foco_host.dart';

void main() {
  final inicio = DateTime.utc(2026, 10, 13, 12);

  SessaoFoco snapshot(EstadoSessaoFoco estado) => SessaoFoco(
    id: 'foco-host',
    concursoId: 'c1',
    concursoNome: 'Receita',
    materiaId: 'm1',
    materiaNome: 'Português',
    estado: estado,
    iniciadoEm: inicio,
    duracaoAcumuladaSegundos: estado == EstadoSessaoFoco.executando ? 0 : 300,
    retomadoEm: estado == EstadoSessaoFoco.executando ? inicio : null,
    updatedAt: inicio,
    origemUltimaTransicao: 'teste',
    modoFocoAtivo: true,
    historicoRegistrado: false,
  );

  Future<
    ({
      SessaoFocoController controller,
      _Repository repository,
      _Gateway gateway,
      _Writer writer,
    })
  >
  mount(WidgetTester tester, {SessaoFoco? local, SessaoFoco? native}) async {
    final repository = _Repository()..value = local;
    final gateway = _Gateway()..snapshot = native;
    final writer = _Writer();
    final controller = SessaoFocoController(
      repository: repository,
      historicoWriter: writer,
      notificationGateway: gateway,
      agora: () => inicio.add(const Duration(minutes: 10)),
      gerarId: () => 'novo',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: SessaoFocoHost(
          controller: controller,
          child: const Scaffold(body: Text('conteúdo')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (
      controller: controller,
      repository: repository,
      gateway: gateway,
      writer: writer,
    );
  }

  testWidgets('sem sessão mostra conteúdo sem diálogo', (tester) async {
    final context = await mount(tester);

    expect(find.text('conteúdo'), findsOneWidget);
    expect(find.text('Sessão interrompida'), findsNothing);
    expect(
      SessaoFocoHost.controllerOf(tester.element(find.text('conteúdo'))),
      same(context.controller),
    );
  });

  testWidgets('sessão executando oferece continuar ou encerrar', (
    tester,
  ) async {
    final context = await mount(
      tester,
      local: snapshot(EstadoSessaoFoco.executando),
    );

    expect(find.text('Sessão interrompida'), findsOneWidget);
    expect(find.text('Português'), findsOneWidget);
    expect(find.text('Continuar'), findsOneWidget);
    expect(find.text('Encerrar e salvar'), findsOneWidget);

    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(context.controller.sessaoAtual, isNotNull);
  });

  testWidgets('Continuar chama onContinuar para reabrir o cronômetro', (
    tester,
  ) async {
    var chamadas = 0;
    final controller = SessaoFocoController(
      repository: _Repository()..value = snapshot(EstadoSessaoFoco.executando),
      historicoWriter: _Writer(),
      notificationGateway: _Gateway(),
      agora: () => inicio.add(const Duration(minutes: 10)),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: SessaoFocoHost(
          controller: controller,
          onContinuar: () => chamadas++,
          child: const Scaffold(body: Text('conteúdo')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(chamadas, 1);
    expect(controller.sessaoAtual, isNotNull);

    // O tempo vem do relógio: 10 min depois do início, sem depender da tela.
    expect(controller.duracaoEm(inicio.add(const Duration(minutes: 10))), 600);
  });

  testWidgets('sessão pausada é restaurada sem iniciar contagem', (
    tester,
  ) async {
    final context = await mount(
      tester,
      local: snapshot(EstadoSessaoFoco.pausada),
    );

    expect(find.text('Sessão interrompida'), findsNothing);
    expect(
      context.controller.duracaoEm(inicio.add(const Duration(hours: 1))),
      300,
    );
  });

  testWidgets('encerramento nativo pendente registra uma única vez', (
    tester,
  ) async {
    final context = await mount(
      tester,
      native: snapshot(EstadoSessaoFoco.encerradaPendente),
    );

    expect(context.writer.ids, ['foco-host']);
    expect(context.controller.sessaoAtual, isNull);
    expect(find.text('Sessão interrompida'), findsNothing);
  });

  testWidgets('resume sincroniza exatamente uma vez', (tester) async {
    final context = await mount(tester);
    final readsBefore = context.gateway.readCount;

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(context.gateway.readCount, readsBefore + 1);
  });
}

class _Repository implements SessaoFocoRepository {
  SessaoFoco? value;

  @override
  Future<SessaoFoco?> ler() async => value;

  @override
  Future<void> remover() async => value = null;

  @override
  Future<void> salvar(SessaoFoco sessao) async => value = sessao;
}

class _Gateway implements FocusNotificationGateway {
  SessaoFoco? snapshot;
  int readCount = 0;

  @override
  bool get isSupported => true;

  @override
  Future<void> clear() async => snapshot = null;

  @override
  Future<void> openDigitalWellbeingSettings() async {}

  @override
  Future<void> publish(SessaoFoco sessao) async => snapshot = sessao;

  @override
  Future<SessaoFoco?> readSnapshot() async {
    readCount += 1;
    return snapshot;
  }
}

class _Writer implements SessaoHistoricoWriter {
  final List<String> ids = <String>[];

  @override
  Future<void> registrar(SessaoFoco sessao) async {
    if (!ids.contains(sessao.id)) ids.add(sessao.id);
  }
}

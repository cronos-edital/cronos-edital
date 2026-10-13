import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/domain/models/sessao_foco.dart';
import 'package:tracker_editais/servicos/focus_notification_gateway.dart';
import 'package:tracker_editais/servicos/sessao_foco_controller.dart';
import 'package:tracker_editais/servicos/sessao_foco_repository.dart';

void main() {
  final inicio = DateTime.utc(2026, 10, 13, 12);
  late DateTime agora;
  late List<String> eventos;
  late _FakeRepository repository;
  late _FakeGateway gateway;
  late _FakeWriter writer;
  late SessaoFocoController controller;

  SessaoFoco snapshot({
    EstadoSessaoFoco estado = EstadoSessaoFoco.executando,
    DateTime? updatedAt,
    bool registrado = false,
  }) {
    return SessaoFoco(
      id: 'foco-1',
      concursoId: 'c1',
      concursoNome: 'Receita',
      materiaId: 'm1',
      materiaNome: 'Português',
      estado: estado,
      iniciadoEm: inicio,
      duracaoAcumuladaSegundos: estado == EstadoSessaoFoco.executando ? 0 : 300,
      retomadoEm: estado == EstadoSessaoFoco.executando ? inicio : null,
      updatedAt: updatedAt ?? inicio,
      origemUltimaTransicao: 'teste',
      modoFocoAtivo: true,
      historicoRegistrado: registrado,
    );
  }

  setUp(() {
    agora = inicio;
    eventos = <String>[];
    repository = _FakeRepository(eventos);
    gateway = _FakeGateway(eventos);
    writer = _FakeWriter(eventos);
    controller = SessaoFocoController(
      repository: repository,
      historicoWriter: writer,
      notificationGateway: gateway,
      agora: () => agora,
      gerarId: () => 'foco-1',
    )..addListener(() => eventos.add('notify'));
  });

  test('inicia persistindo antes de publicar e notificar', () async {
    await controller.iniciar(
      concursoId: 'c1',
      concursoNome: 'Receita',
      materiaId: 'm1',
      materiaNome: 'Português',
      modoFocoAtivo: true,
    );

    expect(controller.sessaoAtual?.id, 'foco-1');
    expect(eventos, ['repository.save', 'gateway.publish', 'notify']);
  });

  test('rejeita concurso e matéria vazios', () async {
    expect(
      () => controller.iniciar(
        concursoId: '',
        concursoNome: 'Receita',
        materiaId: 'm1',
        materiaNome: 'Português',
        modoFocoAtivo: false,
      ),
      throwsArgumentError,
    );
    expect(
      () => controller.iniciar(
        concursoId: 'c1',
        concursoNome: 'Receita',
        materiaId: ' ',
        materiaNome: 'Português',
        modoFocoAtivo: false,
      ),
      throwsArgumentError,
    );
  });

  test('pausa, retoma e descarta sessão persistida', () async {
    repository.value = snapshot();
    await controller.inicializar();
    eventos.clear();
    agora = inicio.add(const Duration(minutes: 5));

    await controller.pausar();
    expect(controller.sessaoAtual?.estado, EstadoSessaoFoco.pausada);
    expect(controller.duracaoEm(agora), 300);

    agora = inicio.add(const Duration(minutes: 10));
    await controller.retomar();
    expect(controller.sessaoAtual?.estado, EstadoSessaoFoco.executando);

    await controller.descartar();
    expect(controller.sessaoAtual, isNull);
    expect(repository.value, isNull);
    expect(gateway.cleared, isTrue);
  });

  test('falha de persistência não altera estado nem publica', () async {
    repository.throwOnSave = true;

    await expectLater(
      controller.iniciar(
        concursoId: 'c1',
        concursoNome: 'Receita',
        materiaId: 'm1',
        materiaNome: 'Português',
        modoFocoAtivo: true,
      ),
      throwsStateError,
    );

    expect(controller.sessaoAtual, isNull);
    expect(gateway.published, isEmpty);
  });

  test('falha de notificação preserva sessão e expõe erro', () async {
    gateway.throwOnPublish = true;

    await controller.iniciar(
      concursoId: 'c1',
      concursoNome: 'Receita',
      materiaId: 'm1',
      materiaNome: 'Português',
      modoFocoAtivo: true,
    );

    expect(repository.value, isNotNull);
    expect(controller.sessaoAtual, isNotNull);
    expect(controller.erroNotificacao, isA<StateError>());
  });

  test('sincronização adota snapshot mais recente', () async {
    final local = snapshot(updatedAt: inicio.add(const Duration(minutes: 1)));
    final nativo = snapshot(
      estado: EstadoSessaoFoco.pausada,
      updatedAt: inicio.add(const Duration(minutes: 2)),
    );
    repository.value = local;
    gateway.snapshot = nativo;
    await controller.inicializar();

    await controller.sincronizarComAndroid();

    expect(controller.sessaoAtual?.estado, EstadoSessaoFoco.pausada);
    expect(repository.value?.estado, EstadoSessaoFoco.pausada);
  });

  test('empate prioriza encerrada, pausada e executando nessa ordem', () async {
    final instante = inicio.add(const Duration(minutes: 5));
    final casos = <(EstadoSessaoFoco, EstadoSessaoFoco)>[
      (EstadoSessaoFoco.executando, EstadoSessaoFoco.pausada),
      (EstadoSessaoFoco.pausada, EstadoSessaoFoco.encerradaPendente),
    ];

    for (final (localEstado, nativoEstado) in casos) {
      repository.value = snapshot(estado: localEstado, updatedAt: instante);
      gateway.snapshot = snapshot(estado: nativoEstado, updatedAt: instante);
      writer.registered.clear();
      await controller.inicializar();
      await controller.sincronizarComAndroid();

      if (nativoEstado == EstadoSessaoFoco.encerradaPendente) {
        expect(writer.registered, ['foco-1']);
        expect(controller.sessaoAtual, isNull);
      } else {
        expect(controller.sessaoAtual?.estado, nativoEstado);
      }
    }
  });

  test('encerramento repetido registra histórico uma única vez', () async {
    repository.value = snapshot();
    await controller.inicializar();
    agora = inicio.add(const Duration(minutes: 5));

    await controller.encerrarESalvar();
    await controller.encerrarESalvar();

    expect(writer.registered, ['foco-1']);
    expect(controller.sessaoAtual, isNull);
    expect(repository.value, isNull);
  });
}

class _FakeRepository implements SessaoFocoRepository {
  _FakeRepository(this.events);

  final List<String> events;
  SessaoFoco? value;
  bool throwOnSave = false;

  @override
  Future<SessaoFoco?> ler() async => value;

  @override
  Future<void> remover() async {
    events.add('repository.remove');
    value = null;
  }

  @override
  Future<void> salvar(SessaoFoco sessao) async {
    events.add('repository.save');
    if (throwOnSave) throw StateError('falha de persistência');
    value = sessao;
  }
}

class _FakeGateway implements FocusNotificationGateway {
  _FakeGateway(this.events);

  final List<String> events;
  final List<SessaoFoco> published = <SessaoFoco>[];
  SessaoFoco? snapshot;
  bool throwOnPublish = false;
  bool cleared = false;

  @override
  bool get isSupported => true;

  @override
  Future<void> clear() async {
    events.add('gateway.clear');
    cleared = true;
    snapshot = null;
  }

  @override
  Future<void> openDigitalWellbeingSettings() async {}

  @override
  Future<void> publish(SessaoFoco sessao) async {
    events.add('gateway.publish');
    if (throwOnPublish) throw StateError('notificação indisponível');
    published.add(sessao);
    snapshot = sessao;
  }

  @override
  Future<SessaoFoco?> readSnapshot() async => snapshot;
}

class _FakeWriter implements SessaoHistoricoWriter {
  _FakeWriter(this.events);

  final List<String> events;
  final List<String> registered = <String>[];

  @override
  Future<void> registrar(SessaoFoco sessao) async {
    events.add('writer.register');
    if (!registered.contains(sessao.id)) registered.add(sessao.id);
  }
}

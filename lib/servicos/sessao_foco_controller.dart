import 'package:flutter/foundation.dart';

import '../db/app_storage.dart';
import '../domain/models/sessao_foco.dart';
import 'focus_notification_gateway.dart';
import 'sessao_foco_repository.dart';

abstract interface class SessaoHistoricoWriter {
  Future<void> registrar(SessaoFoco sessao);
}

class AppStorageSessaoHistoricoWriter implements SessaoHistoricoWriter {
  final AppStorage _storage;

  const AppStorageSessaoHistoricoWriter(this._storage);

  @override
  Future<void> registrar(SessaoFoco sessao) {
    return _storage.registrarSessaoLocal(<String, dynamic>{
      'id': sessao.id,
      'concursoId': sessao.concursoId,
      'concursoNome': sessao.concursoNome,
      'materiaId': sessao.materiaId,
      'materiaNome': sessao.materiaNome,
      'topicoId': sessao.topicoId,
      'data': sessao.iniciadoEm.toIso8601String().substring(0, 10),
      'horaInicio': sessao.iniciadoEm.toIso8601String(),
      'duracaoSegundos': sessao.duracaoAcumuladaSegundos,
      'origem': 'modo_foco_assistido',
    });
  }
}

class SessaoFocoController extends ChangeNotifier {
  SessaoFocoController({
    required SessaoFocoRepository repository,
    required SessaoHistoricoWriter historicoWriter,
    required FocusNotificationGateway notificationGateway,
    DateTime Function()? agora,
    String Function()? gerarId,
  }) : _repository = repository,
       _historicoWriter = historicoWriter,
       _notificationGateway = notificationGateway,
       _agora = agora ?? DateTime.now,
       _gerarId =
           gerarId ?? (() => 'foco_${DateTime.now().microsecondsSinceEpoch}');

  final SessaoFocoRepository _repository;
  final SessaoHistoricoWriter _historicoWriter;
  final FocusNotificationGateway _notificationGateway;
  final DateTime Function() _agora;
  final String Function() _gerarId;

  SessaoFoco? _sessaoAtual;
  Object? _erroNotificacao;

  SessaoFoco? get sessaoAtual => _sessaoAtual;
  Object? get erroNotificacao => _erroNotificacao;
  bool get notificacaoSuportada => _notificationGateway.isSupported;

  Future<void> inicializar() async {
    _sessaoAtual = await _repository.ler();
    notifyListeners();
  }

  Future<void> iniciar({
    required String concursoId,
    required String concursoNome,
    required String materiaId,
    required String materiaNome,
    String? topicoId,
    required bool modoFocoAtivo,
  }) async {
    _validarId(concursoId, 'concursoId');
    _validarId(materiaId, 'materiaId');
    if (_sessaoAtual != null) {
      throw StateError('Já existe uma sessão de foco ativa.');
    }

    final instante = _agora();
    final sessao = SessaoFoco(
      id: _gerarId(),
      concursoId: concursoId,
      concursoNome: concursoNome,
      materiaId: materiaId,
      materiaNome: materiaNome,
      topicoId: topicoId,
      estado: EstadoSessaoFoco.executando,
      iniciadoEm: instante,
      duracaoAcumuladaSegundos: 0,
      retomadoEm: instante,
      updatedAt: instante,
      origemUltimaTransicao: 'flutter',
      modoFocoAtivo: modoFocoAtivo,
      historicoRegistrado: false,
    );

    await _repository.salvar(sessao);
    _sessaoAtual = sessao;
    await _publicarSeNecessario(sessao);
    notifyListeners();
  }

  Future<void> pausar() async {
    final atual = _sessaoAtual;
    if (atual == null) return;
    await _aplicarTransicao(atual.pausar(_agora(), 'flutter'));
  }

  Future<void> retomar() async {
    final atual = _sessaoAtual;
    if (atual == null) return;
    await _aplicarTransicao(atual.retomar(_agora(), 'flutter'));
  }

  Future<void> encerrarESalvar() async {
    final atual = _sessaoAtual;
    if (atual == null) return;
    final encerrada = atual.encerrar(_agora(), 'flutter');
    await _repository.salvar(encerrada);
    _sessaoAtual = encerrada;
    await _finalizarEncerrada(encerrada);
  }

  Future<void> descartar() async {
    if (_sessaoAtual == null) return;
    await _repository.remover();
    await _limparNotificacao();
    _sessaoAtual = null;
    notifyListeners();
  }

  int duracaoEm(DateTime instante) => _sessaoAtual?.duracaoEm(instante) ?? 0;

  Future<void> sincronizarComAndroid() async {
    final local = await _repository.ler();
    SessaoFoco? nativa;
    if (_notificationGateway.isSupported) {
      try {
        nativa = await _notificationGateway.readSnapshot();
      } catch (error) {
        _erroNotificacao = error;
      }
    }

    final vencedora = _escolherSnapshot(local, nativa);
    if (vencedora == null) {
      _sessaoAtual = null;
      notifyListeners();
      return;
    }

    if (vencedora.estado == EstadoSessaoFoco.encerradaPendente) {
      await _repository.salvar(vencedora);
      _sessaoAtual = vencedora;
      await _finalizarEncerrada(vencedora);
      return;
    }

    if (!identical(vencedora, local)) {
      await _repository.salvar(vencedora);
    } else if (!identical(vencedora, nativa)) {
      await _publicarSeNecessario(vencedora);
    }
    _sessaoAtual = vencedora;
    notifyListeners();
  }

  Future<void> abrirBemEstarDigital() {
    return _notificationGateway.openDigitalWellbeingSettings();
  }

  Future<void> _aplicarTransicao(SessaoFoco nova) async {
    final atual = _sessaoAtual;
    if (atual == null || identical(atual, nova)) return;
    await _repository.salvar(nova);
    _sessaoAtual = nova;
    await _publicarSeNecessario(nova);
    notifyListeners();
  }

  Future<void> _finalizarEncerrada(SessaoFoco encerrada) async {
    var registrada = encerrada;
    if (!encerrada.historicoRegistrado) {
      await _historicoWriter.registrar(encerrada);
      registrada = encerrada.marcarHistoricoRegistrado(_agora());
      await _repository.salvar(registrada);
    }
    await _repository.remover();
    await _limparNotificacao();
    _sessaoAtual = null;
    notifyListeners();
  }

  Future<void> _publicarSeNecessario(SessaoFoco sessao) async {
    if (!sessao.modoFocoAtivo || !_notificationGateway.isSupported) return;
    try {
      await _notificationGateway.publish(sessao);
      _erroNotificacao = null;
    } catch (error) {
      _erroNotificacao = error;
    }
  }

  Future<void> _limparNotificacao() async {
    if (!_notificationGateway.isSupported) return;
    try {
      await _notificationGateway.clear();
      _erroNotificacao = null;
    } catch (error) {
      _erroNotificacao = error;
    }
  }

  static SessaoFoco? _escolherSnapshot(SessaoFoco? local, SessaoFoco? nativa) {
    if (local == null) return nativa;
    if (nativa == null) return local;
    final comparacao = local.updatedAt.compareTo(nativa.updatedAt);
    if (comparacao > 0) return local;
    if (comparacao < 0) return nativa;
    return _prioridade(local.estado) >= _prioridade(nativa.estado)
        ? local
        : nativa;
  }

  static int _prioridade(EstadoSessaoFoco estado) => switch (estado) {
    EstadoSessaoFoco.executando => 0,
    EstadoSessaoFoco.pausada => 1,
    EstadoSessaoFoco.encerradaPendente => 2,
  };

  static void _validarId(String value, String field) {
    if (value.trim().isEmpty) throw ArgumentError.value(value, field);
  }
}

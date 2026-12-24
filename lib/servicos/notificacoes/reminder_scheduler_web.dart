import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'lembrete.dart';
import 'reminder_scheduler.dart';

ReminderScheduler criarReminderSchedulerWeb() => WebReminderScheduler();

/// Lembretes na web/PWA (issue #67) sem servidor de push: a Notification
/// API só dispara enquanto o app está aberto (aba ou PWA instalado). Ao
/// abrir, os lembretes de hoje que já passaram e ainda não foram mostrados
/// aparecem imediatamente.
class WebReminderScheduler implements ReminderScheduler {
  WebReminderScheduler();

  static const _chaveDisparados = 'cronos_lembretes_disparados';

  List<Lembrete> _agenda = const [];
  Timer? _timer;

  @override
  String get capacidade =>
      'Na versão web/PWA os lembretes só aparecem com o app aberto (aba ou '
      'app instalado). Não há aviso com o app fechado: isso exigiria um '
      'servidor de push, que o projeto não usa. No iPhone/iPad, instale o '
      'PWA na tela inicial (iOS 16.4+) para permitir notificações.';

  bool get _apiDisponivel => globalContext.has('Notification');

  @override
  bool get suportado => _apiDisponivel;

  @override
  Future<bool> temPermissao() async =>
      _apiDisponivel && web.Notification.permission == 'granted';

  @override
  Future<bool> pedirPermissao() async {
    if (!_apiDisponivel) return false;
    final r = await web.Notification.requestPermission().toDart;
    return r.toDart == 'granted';
  }

  @override
  Future<void> substituirTodos(List<Lembrete> lembretes) async {
    _agenda = List.of(lembretes);
    _timer?.cancel();
    if (_agenda.isEmpty) return;
    await _verificar();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _verificar());
  }

  @override
  Future<void> cancelarTodos() async {
    _timer?.cancel();
    _timer = null;
    _agenda = const [];
  }

  Set<String> _lerDisparados() {
    final raw = web.window.localStorage.getItem(_chaveDisparados) ?? '';
    return raw.split(',').where((s) => s.isNotEmpty).toSet();
  }

  void _gravarDisparados(Set<String> ids) {
    // Mantém só os mais recentes para não crescer sem limite.
    final lista = ids.toList();
    final recorte = lista.length > 300
        ? lista.sublist(lista.length - 300)
        : lista;
    web.window.localStorage.setItem(_chaveDisparados, recorte.join(','));
  }

  Future<void> _verificar() async {
    if (!await temPermissao()) return;
    final agora = DateTime.now();
    final disparados = _lerDisparados();
    var mudou = false;
    for (final l in _agenda) {
      if (l.quando.isAfter(agora)) continue;
      // Só mostra atrasados do próprio dia (ex.: resumo das 8h ao abrir às 10h).
      if (agora.difference(l.quando) > const Duration(hours: 18)) continue;
      final chave = '${l.id}@${l.quando.millisecondsSinceEpoch}';
      if (disparados.contains(chave)) continue;
      disparados.add(chave);
      mudou = true;
      await _mostrar(l);
    }
    if (mudou) _gravarDisparados(disparados);
  }

  Future<void> _mostrar(Lembrete l) async {
    final opcoes = web.NotificationOptions(
      body: l.corpo,
      tag: 'cronos-${l.id}',
      icon: 'icons/Icon-192.png',
    );
    try {
      final sw = web.window.navigator.serviceWorker;
      final reg = await sw.getRegistration().toDart;
      if (reg != null) {
        await reg.showNotification(l.titulo, opcoes).toDart;
        return;
      }
    } catch (_) {
      // Sem service worker (ou bloqueado): cai no construtor direto.
    }
    try {
      web.Notification(l.titulo, opcoes);
    } catch (_) {
      // Navegadores que exigem service worker para notificar (Chrome no
      // Android) sem um registrado: não há como mostrar.
    }
  }
}

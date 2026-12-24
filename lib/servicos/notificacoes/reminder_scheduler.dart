import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'lembrete.dart';
import 'reminder_scheduler_web_stub.dart'
    if (dart.library.js_interop) 'reminder_scheduler_web.dart';

/// Agenda lembretes na plataforma (Android nativo, web enquanto aberto,
/// no-op nas demais).
abstract interface class ReminderScheduler {
  /// O que esta plataforma consegue fazer, mostrado nas preferências.
  String get capacidade;
  bool get suportado;

  Future<bool> temPermissao();
  Future<bool> pedirPermissao();

  /// Substitui todos os lembretes agendados.
  Future<void> substituirTodos(List<Lembrete> lembretes);
  Future<void> cancelarTodos();
}

const _canal = MethodChannel('com.cronosedital.app/reminders');

ReminderScheduler criarReminderScheduler({TargetPlatform? plataforma}) {
  if (kIsWeb) return criarReminderSchedulerWeb();
  final alvo = plataforma ?? defaultTargetPlatform;
  if (alvo == TargetPlatform.android) return const AndroidReminderScheduler();
  return const ReminderSchedulerIndisponivel();
}

class AndroidReminderScheduler implements ReminderScheduler {
  const AndroidReminderScheduler({this._channel = _canal});

  final MethodChannel _channel;

  @override
  String get capacidade =>
      'Lembretes chegam com o app fechado e voltam a ser agendados após '
      'reiniciar o aparelho. O Android pode atrasá-los alguns minutos para '
      'economizar bateria.';

  @override
  bool get suportado => true;

  @override
  Future<bool> temPermissao() async =>
      await _channel.invokeMethod<bool>('hasPermission') ?? false;

  @override
  Future<bool> pedirPermissao() async =>
      await _channel.invokeMethod<bool>('requestPermission') ?? false;

  @override
  Future<void> substituirTodos(List<Lembrete> lembretes) =>
      _channel.invokeMethod<void>(
        'replaceAll',
        jsonEncode([for (final l in lembretes) l.toNativeJson()]),
      );

  @override
  Future<void> cancelarTodos() => _channel.invokeMethod<void>('cancelAll');
}

class ReminderSchedulerIndisponivel implements ReminderScheduler {
  const ReminderSchedulerIndisponivel();

  @override
  String get capacidade =>
      'Lembretes ainda não estão disponíveis nesta plataforma. Use a Agenda '
      'e a exportação .ics para levar os prazos ao seu calendário.';

  @override
  bool get suportado => false;

  @override
  Future<bool> temPermissao() async => false;

  @override
  Future<bool> pedirPermissao() async => false;

  @override
  Future<void> substituirTodos(List<Lembrete> lembretes) async {}

  @override
  Future<void> cancelarTodos() async {}
}

/// Implementação em memória para testes.
class ReminderSchedulerMemoria implements ReminderScheduler {
  List<Lembrete> agendados = [];
  bool permissao = true;

  @override
  String get capacidade => 'teste';

  @override
  bool get suportado => true;

  @override
  Future<bool> temPermissao() async => permissao;

  @override
  Future<bool> pedirPermissao() async => permissao;

  @override
  Future<void> substituirTodos(List<Lembrete> lembretes) async =>
      agendados = List.of(lembretes);

  @override
  Future<void> cancelarTodos() async => agendados = [];
}

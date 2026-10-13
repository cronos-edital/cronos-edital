import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/models/sessao_foco.dart';
import 'focus_notification_gateway.dart';

const _focusChannel = MethodChannel('com.cronosedital.app/focus');

FocusNotificationGateway createFocusNotificationGateway({
  TargetPlatform? platform,
  MethodChannel channel = _focusChannel,
}) {
  final target = platform ?? defaultTargetPlatform;
  if (target == TargetPlatform.android) {
    return AndroidFocusNotificationGateway(channel: channel);
  }
  return const UnsupportedFocusNotificationGateway();
}

class AndroidFocusNotificationGateway implements FocusNotificationGateway {
  const AndroidFocusNotificationGateway({MethodChannel channel = _focusChannel})
    : _channel = channel;

  final MethodChannel _channel;

  @override
  bool get isSupported => true;

  @override
  Future<void> publish(SessaoFoco sessao) {
    return _channel.invokeMethod<void>('publish', jsonEncode(sessao.toJson()));
  }

  @override
  Future<void> clear() => _channel.invokeMethod<void>('clear');

  @override
  Future<SessaoFoco?> readSnapshot() async {
    final raw = await _channel.invokeMethod<String>('readSnapshot');
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) throw const FormatException('Snapshot inválido');
      return SessaoFoco.fromJson(Map<String, dynamic>.from(decoded));
    } on FormatException {
      await clear();
      return null;
    }
  }

  @override
  Future<void> openDigitalWellbeingSettings() {
    return _channel.invokeMethod<void>('openDigitalWellbeingSettings');
  }
}

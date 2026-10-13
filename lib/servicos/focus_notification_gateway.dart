import '../domain/models/sessao_foco.dart';

abstract interface class FocusNotificationGateway {
  bool get isSupported;

  Future<void> publish(SessaoFoco sessao);

  Future<void> clear();

  Future<SessaoFoco?> readSnapshot();

  Future<void> openDigitalWellbeingSettings();
}

class UnsupportedFocusNotificationGateway implements FocusNotificationGateway {
  const UnsupportedFocusNotificationGateway();

  @override
  bool get isSupported => false;

  @override
  Future<void> clear() async {}

  @override
  Future<void> openDigitalWellbeingSettings() async {}

  @override
  Future<void> publish(SessaoFoco sessao) async {}

  @override
  Future<SessaoFoco?> readSnapshot() async => null;
}

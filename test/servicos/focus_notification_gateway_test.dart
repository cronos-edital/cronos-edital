import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/domain/models/sessao_foco.dart';
import 'package:tracker_editais/servicos/android_focus_notification_gateway.dart';
import 'package:tracker_editais/servicos/focus_notification_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.cronosedital.app/focus');
  final inicio = DateTime.utc(2026, 10, 13, 12);
  final sessao = SessaoFoco(
    id: 'foco-gateway',
    concursoId: 'c1',
    concursoNome: 'Receita',
    materiaId: 'm1',
    materiaNome: 'Português',
    estado: EstadoSessaoFoco.executando,
    iniciadoEm: inicio,
    duracaoAcumuladaSegundos: 0,
    retomadoEm: inicio,
    updatedAt: inicio,
    origemUltimaTransicao: 'teste',
    modoFocoAtivo: true,
    historicoRegistrado: false,
  );

  late List<MethodCall> calls;
  Object? readResult;

  setUp(() {
    calls = <MethodCall>[];
    readResult = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'readSnapshot') return readResult;
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('publica snapshot JSON pelo canal Android', () async {
    final gateway = AndroidFocusNotificationGateway(channel: channel);

    await gateway.publish(sessao);

    expect(calls.single.method, 'publish');
    expect(jsonDecode(calls.single.arguments as String), sessao.toJson());
  });

  test('lê snapshot e retorna null quando Android não possui estado', () async {
    final gateway = AndroidFocusNotificationGateway(channel: channel);

    expect(await gateway.readSnapshot(), isNull);
    expect(calls.single.method, 'readSnapshot');

    calls.clear();
    readResult = jsonEncode(sessao.toJson());
    expect((await gateway.readSnapshot())?.toJson(), sessao.toJson());
  });

  test('JSON nativo inválido é limpo e tratado como ausente', () async {
    final gateway = AndroidFocusNotificationGateway(channel: channel);
    readResult = '{invalido';

    expect(await gateway.readSnapshot(), isNull);
    expect(calls.map((call) => call.method), ['readSnapshot', 'clear']);
  });

  test('encaminha limpeza e abertura do Bem-estar Digital', () async {
    final gateway = AndroidFocusNotificationGateway(channel: channel);

    await gateway.clear();
    await gateway.openDigitalWellbeingSettings();

    expect(calls.map((call) => call.method), [
      'clear',
      'openDigitalWellbeingSettings',
    ]);
  });

  test('factory escolhe implementação pela plataforma', () {
    expect(
      createFocusNotificationGateway(
        platform: TargetPlatform.android,
        channel: channel,
      ),
      isA<AndroidFocusNotificationGateway>(),
    );
    expect(
      createFocusNotificationGateway(
        platform: TargetPlatform.linux,
        channel: channel,
      ),
      isA<UnsupportedFocusNotificationGateway>(),
    );
  });

  test('gateway não suportado não chama canal nativo', () async {
    const gateway = UnsupportedFocusNotificationGateway();

    expect(gateway.isSupported, isFalse);
    expect(await gateway.readSnapshot(), isNull);
    await gateway.publish(sessao);
    await gateway.clear();
    await gateway.openDigitalWellbeingSettings();

    expect(calls, isEmpty);
  });
}

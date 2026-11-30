import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker_editais/servicos/offline_license.dart';
import 'package:tracker_editais/servicos/premium_gate.dart';

void main() {
  final algorithm = Ed25519();
  late DateTime agora;
  late StatusLicencaRemota? resposta;
  late int consultas;
  late SimpleKeyPairData chaves;
  String? substituta;

  Future<String> assinar(DateTime validade) async {
    final payload = utf8.encode(
      jsonEncode(<String, Object>{
        'deviceCode': 'DEVICE-1',
        'expiresAt': validade.toIso8601String(),
        'products': <String>['premium_yearly'],
      }),
    );
    final signature = await algorithm.sign(payload, keyPair: chaves);
    return '${base64UrlEncode(payload).replaceAll('=', '')}.'
        '${base64UrlEncode(signature.bytes).replaceAll('=', '')}';
  }

  Future<OfflineLicenseService> servicoAtivado() async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'ct_offline_license_device_code': 'DEVICE-1',
    });
    chaves = await (await algorithm.newKeyPair()).extract();
    final token = await assinar(DateTime.utc(2030));
    final servico = OfflineLicenseService(
      verifier: OfflineLicenseVerifier(
        publicKey: await chaves.extractPublicKey(),
        clock: () => agora,
      ),
      clock: () => agora,
      consultarStatus: (_) async {
        consultas++;
        return resposta;
      },
      buscarSubstituta: (_) async => substituta,
    );
    expect(await servico.activate(token), isTrue);
    return servico;
  }

  setUp(() {
    agora = DateTime.utc(2029);
    resposta = StatusLicencaRemota.ativa;
    consultas = 0;
    substituta = null;
  });

  test('renovação entrega o código novo e mantém o Premium', () async {
    final servico = await servicoAtivado();
    substituta = await assinar(DateTime.utc(2031));
    resposta = StatusLicencaRemota.substituida;

    await servico.revalidarOnline();

    expect(await servico.activeToken(), substituta);
    expect(await PremiumGate.instance.isPremium(), isTrue);
  });

  test('substituta inválida ou ausente mantém a licença atual', () async {
    final servico = await servicoAtivado();
    final atual = await servico.activeToken();
    resposta = StatusLicencaRemota.substituida;

    await servico.revalidarOnline();
    substituta = 'lixo.lixo';
    agora = agora.add(const Duration(days: 2));
    await servico.revalidarOnline();

    expect(await servico.activeToken(), atual);
  });

  test('licença revogada no servidor perde o Premium e é removida', () async {
    final servico = await servicoAtivado();
    resposta = StatusLicencaRemota.revogada;

    await servico.revalidarOnline();

    expect(await PremiumGate.instance.isPremium(), isFalse);
    expect(await servico.activeToken(), isNull);
  });

  test('licença expirada no servidor perde o Premium', () async {
    final servico = await servicoAtivado();
    resposta = StatusLicencaRemota.expirada;

    await servico.revalidarOnline();

    expect(await servico.activeToken(), isNull);
  });

  test('falha de rede mantém o Premium', () async {
    final servico = await servicoAtivado();
    resposta = null;

    await servico.revalidarOnline();

    expect(await PremiumGate.instance.isPremium(), isTrue);
    expect(await servico.activeToken(), isNotNull);
  });

  test('licença desconhecida do servidor mantém o Premium', () async {
    final servico = await servicoAtivado();
    resposta = StatusLicencaRemota.desconhecida;

    await servico.revalidarOnline();

    expect(await PremiumGate.instance.isPremium(), isTrue);
  });

  test('consulta o servidor no máximo uma vez a cada 24 horas', () async {
    final servico = await servicoAtivado();

    await servico.revalidarOnline();
    agora = agora.add(const Duration(hours: 23));
    await servico.revalidarOnline();
    expect(consultas, 1);

    agora = agora.add(const Duration(hours: 2));
    await servico.revalidarOnline();
    expect(consultas, 2);
  });

  test('sem confirmação por 30 dias suspende e reconectar devolve', () async {
    final servico = await servicoAtivado();
    resposta = null;
    agora = agora.add(const Duration(days: 31));

    expect(await servico.initialize(), isFalse);
    expect(await PremiumGate.instance.isPremium(), isFalse);
    expect(await servico.activeToken(), isNull);

    resposta = StatusLicencaRemota.ativa;
    await servico.revalidarOnline();

    expect(await PremiumGate.instance.isPremium(), isTrue);
    expect(await servico.activeToken(), isNotNull);
  });

  test('licença anterior à atualização ganha novo prazo de 30 dias', () async {
    final servico = await servicoAtivado();
    final preferencias = await SharedPreferences.getInstance();
    await preferencias.remove('ct_offline_license_last_online_ok');
    agora = agora.add(const Duration(days: 31));

    expect(await servico.initialize(), isTrue);
  });

  group('consultarStatusLicenca', () {
    Future<StatusLicencaRemota?> consultar(http.Response resposta) {
      return consultarStatusLicenca(
        'TOKEN',
        cliente: MockClient((request) async {
          expect(request.url.path, '/api/licenca/status');
          expect(jsonDecode(request.body), <String, String>{'token': 'TOKEN'});
          expect(request.headers['Content-Type'], contains('application/json'));
          return resposta;
        }),
      );
    }

    test('interpreta os estados do servidor', () async {
      expect(
        await consultar(http.Response('{"status":"revogada"}', 200)),
        StatusLicencaRemota.revogada,
      );
      expect(
        await consultar(http.Response('{"status":"ativa"}', 200)),
        StatusLicencaRemota.ativa,
      );
    });

    test('erro do servidor ou resposta estranha não decide nada', () async {
      expect(await consultar(http.Response('erro', 500)), isNull);
      expect(await consultar(http.Response('não é json', 200)), isNull);
      expect(await consultar(http.Response('{"status":"x"}', 200)), isNull);
      expect(
        await consultar(http.Response('{"status":"revogada"}', 404)),
        isNull,
      );
    });
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:ferramenta_gerar_licenca/banco_licencas.dart';
import 'package:ferramenta_gerar_licenca/notificacoes_editais_api.dart';
import 'package:test/test.dart';

void main() {
  test('rejeita URL PostgreSQL ausente', () async {
    await expectLater(
      BancoLicencas.conectar(databaseUrl: ''),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('converte colunas TIMESTAMPTZ em texto ISO-8601', () {
    final linha = linhaLicencasJson({
      'id': 1,
      'emitido_em': DateTime.utc(2026, 3, 4, 12),
      'valido_ate': null,
    });
    expect(linha['emitido_em'], '2026-03-04T12:00:00.000Z');
    expect(linha['valido_ate'], isNull);
    expect(linha['id'], 1);
    expect(() => jsonEncode(linha), returnsNormally);
  });

  final databaseUrl = Platform.environment['TEST_DATABASE_URL'];
  group('fila de notificações por dispositivo', () {
    late BancoLicencas banco;
    var bancoConectado = false;
    const tokenA = 'licenca-dispositivo-a';
    const tokenB = 'licenca-dispositivo-b';

    setUpAll(() async {
      if (databaseUrl == null || databaseUrl.isEmpty) return;
      banco = await BancoLicencas.conectar(databaseUrl: databaseUrl);
      bancoConectado = true;
    });

    tearDownAll(() async {
      if (bancoConectado) await banco.close();
    });

    test(
      'entrega e lê somente as notificações do dispositivo autenticado',
      () async {
        if (databaseUrl == null || databaseUrl.isEmpty) return;
        final sufixo = DateTime.now().microsecondsSinceEpoch
            .toRadixString(36)
            .toUpperCase()
            .padLeft(21, '0');
        final codigoA = 'A$sufixo';
        final codigoB = 'B$sufixo';
        final usuarioA = await banco.criarUsuario(
          nome: 'Assinante A',
          email:
              'assinante-a-${DateTime.now().microsecondsSinceEpoch}@teste.local',
          senha: 'senha-segura',
          planoDias: 30,
        );
        final usuarioB = await banco.criarUsuario(
          nome: 'Assinante B',
          email:
              'assinante-b-${DateTime.now().microsecondsSinceEpoch}@teste.local',
          senha: 'senha-segura',
          planoDias: 30,
        );
        await banco.registrarDispositivo(
          usuarioId: usuarioA['id']! as int,
          deviceCode: codigoA,
        );
        await banco.registrarDispositivo(
          usuarioId: usuarioB['id']! as int,
          deviceCode: codigoB,
        );
        await banco.liberarDispositivo(
          usuarioId: usuarioA['id']! as int,
          gerar: (_, _) async => {
            'codigo': tokenA,
            'emitidoEm': DateTime.now().toUtc().toIso8601String(),
            'validoAte': DateTime.now()
                .toUtc()
                .add(const Duration(days: 1))
                .toIso8601String(),
          },
        );
        await banco.liberarDispositivo(
          usuarioId: usuarioB['id']! as int,
          gerar: (_, _) async => {
            'codigo': tokenB,
            'emitidoEm': DateTime.now().toUtc().toIso8601String(),
            'validoAte': DateTime.now()
                .toUtc()
                .add(const Duration(days: 1))
                .toIso8601String(),
          },
        );

        final criada = await banco.criarNotificacaoEdital(
          usuarioId: usuarioA['id']! as int,
          editalId: 'edital-teste',
          titulo: 'Edital de teste',
          orgao: 'Órgão de teste',
        );
        final caixaA = await banco.caixaDeNotificacoes(
          deviceCode: codigoA,
          licenseToken: tokenA,
        );
        final caixaB = await banco.caixaDeNotificacoes(
          deviceCode: codigoB,
          licenseToken: tokenB,
        );

        expect(caixaA['unreadCount'], 1);
        expect((caixaA['items']! as List).single['id'], criada['id']);
        expect(caixaB['items'], isEmpty);
        await expectLater(
          banco.caixaDeNotificacoes(deviceCode: codigoA, licenseToken: tokenB),
          throwsA(isA<DispositivoNaoAutorizado>()),
        );

        final lida = await banco.marcarNotificacaoComoLida(
          notificationId: criada['id']! as int,
          deviceCode: codigoA,
          licenseToken: tokenA,
        );
        expect(lida['lido_em'], isNotNull);
        expect(
          (await banco.caixaDeNotificacoes(
            deviceCode: codigoA,
            licenseToken: tokenA,
          ))['unreadCount'],
          0,
        );
      },
      skip: databaseUrl == null || databaseUrl.isEmpty
          ? 'TEST_DATABASE_URL não configurada.'
          : false,
    );
  });
}

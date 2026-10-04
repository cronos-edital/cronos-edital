import 'dart:io';

import 'package:ferramenta_gerar_licenca/banco_licencas.dart';
import 'package:ferramenta_gerar_licenca/registro_dispositivo.dart';
import 'package:test/test.dart';

/// Comportamento de `registrarDispositivo` contra um PostgreSQL real.
///
/// Um cliente HTTP falso não prova o que importa aqui: se o registro
/// idempotente devolve o mesmo vínculo, e se um aparelho de outra conta é
/// mesmo recusado sem virar dono.
void main() {
  final databaseUrl = Platform.environment['TEST_DATABASE_URL'];

  group('vínculo de dispositivo no primeiro login', () {
    late BancoLicencas banco;
    var conectado = false;

    setUpAll(() async {
      if (databaseUrl == null || databaseUrl.isEmpty) return;
      banco = await BancoLicencas.conectar(databaseUrl: databaseUrl);
      conectado = true;
    });

    tearDownAll(() async {
      if (conectado) await banco.close();
    });

    test(
      'registro novo, idempotência, recusa de aparelho alheio e formato inválido',
      () async {
        if (databaseUrl == null || databaseUrl.isEmpty) return;
        final s = DateTime.now().microsecondsSinceEpoch
            .toRadixString(36)
            .toUpperCase();
        final codigoA = 'A$s'.padRight(22, 'X');
        final codigoB = 'B$s'.padRight(22, 'X');
        final codigoC = 'C$s'.padRight(22, 'X');

        final usuarioA = await banco.criarUsuario(
          nome: 'Assinante A',
          email: 'a-$s@teste.local',
          senha: 'senha-segura',
          planoDias: 30,
        );
        final usuarioB = await banco.criarUsuario(
          nome: 'Assinante B',
          email: 'b-$s@teste.local',
          senha: 'senha-segura',
          planoDias: 30,
        );
        final idA = usuarioA['id']! as int;
        final idB = usuarioB['id']! as int;

        // Primeiro login: registra e fica pendente de liberação.
        final novo = await banco.registrarDispositivo(
          usuarioId: idA,
          deviceCode: codigoA,
        );
        expect(novo.status, StatusRegistroDispositivo.registrado);
        expect(novo.deviceCode, codigoA);

        // Segundo login do mesmo usuário: idempotente, mesmo código.
        final repetido = await banco.registrarDispositivo(
          usuarioId: idA,
          deviceCode: codigoA,
        );
        expect(repetido.status, StatusRegistroDispositivo.jaRegistrado);
        expect(repetido.deviceCode, codigoA);

        // O mesmo aparelho, outra conta: recusado e sem devolver o código.
        final alheio = await banco.registrarDispositivo(
          usuarioId: idB,
          deviceCode: codigoA,
        );
        expect(
          alheio.status,
          StatusRegistroDispositivo.pertencenteAOutroUsuario,
        );
        expect(alheio.deviceCode, isNull);

        // A recusa não criou vínculo para a conta B.
        await _confirmarSemVinculo(banco, idB);

        // B consegue registrar o próprio aparelho depois da recusa.
        final outro = await banco.registrarDispositivo(
          usuarioId: idB,
          deviceCode: codigoB,
        );
        expect(outro.status, StatusRegistroDispositivo.registrado);
        expect(outro.deviceCode, codigoB);

        // A conta A já tem aparelho: um segundo aparelho é recusa legítima,
        // porque `dispositivos.usuario_id` é UNIQUE por desenho.
        await expectLater(
          banco.registrarDispositivo(usuarioId: idA, deviceCode: codigoC),
          throwsStateError,
        );

        // Formato inválido é barrado antes de tocar o banco.
        await expectLater(
          banco.registrarDispositivo(usuarioId: idB, deviceCode: 'curto'),
          throwsA(isA<ArgumentError>()),
        );
      },
      skip: databaseUrl == null || databaseUrl.isEmpty
          ? 'TEST_DATABASE_URL não configurada.'
          : false,
    );
  });
}

/// Confirma que um usuário não está vinculado a nenhum aparelho.
Future<void> _confirmarSemVinculo(BancoLicencas banco, int usuarioId) async {
  final usuarios = await banco.listarUsuarios();
  final usuario = usuarios.firstWhere((u) => u['id'] == usuarioId);
  expect(usuario['device_hash'], isNull);
}

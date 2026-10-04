import 'package:test/test.dart';

import 'package:ferramenta_gerar_licenca/registro_dispositivo.dart';

void main() {
  group('registro de dispositivo no primeiro login', () {
    test('registro novo informa o código pendente de liberação', () {
      const resultado = ResultadoRegistroDispositivo(
        status: StatusRegistroDispositivo.registrado,
        deviceCode: 'CODIGO',
      );

      expect(resultado.status, StatusRegistroDispositivo.registrado);
      expect(resultado.deviceCode, 'CODIGO');
    });

    test('registro repetido do mesmo usuário é idempotente', () {
      const resultado = ResultadoRegistroDispositivo(
        status: StatusRegistroDispositivo.jaRegistrado,
        deviceCode: 'CODIGO',
      );

      expect(
        resultado.deviceCode,
        'CODIGO',
        reason: 'o app precisa do código para mostrar na tela de licença',
      );
    });

    test('dispositivo de outro assinante é recusado sem devolver o código', () {
      const resultado = ResultadoRegistroDispositivo(
        status: StatusRegistroDispositivo.pertencenteAOutroUsuario,
      );

      expect(resultado.deviceCode, isNull);
    });

    test('o mapeamento HTTP distingue pendente, próprio e alheio', () {
      expect(
        respostaDeRegistroDispositivo(
          const ResultadoRegistroDispositivo(
            status: StatusRegistroDispositivo.registrado,
            deviceCode: 'CODIGO',
          ),
        ).statusCode,
        201,
      );
      expect(
        respostaDeRegistroDispositivo(
          const ResultadoRegistroDispositivo(
            status: StatusRegistroDispositivo.jaRegistrado,
            deviceCode: 'CODIGO',
          ),
        ).statusCode,
        200,
      );

      final alheio = respostaDeRegistroDispositivo(
        const ResultadoRegistroDispositivo(
          status: StatusRegistroDispositivo.pertencenteAOutroUsuario,
        ),
      );
      expect(alheio.statusCode, 409);
      expect(alheio.corpo, contains('dispositivo_de_outro_usuario'));
      expect(
        alheio.corpo,
        isNot(contains('CODIGO')),
        reason:
            'não devolver o código alheio ajuda o invasor a confirmar vínculo',
      );
    });

    test('código fora do formato é recusado como entrada inválida', () {
      expect(
        () => validarDeviceCodeParaRegistro('CURTO'),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        validarDeviceCodeParaRegistro('  abcDEF0123456789_-XYZW '),
        'ABCDEF0123456789_-XYZW',
      );
    });
  });
}

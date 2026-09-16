import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/servicos/licenca_service.dart';

void main() {
  test('licença dentro do prazo é considerada válida', () {
    final agora = DateTime.utc(2026, 9, 16, 12);

    expect(
      LicencaService.licencaExpirada(DateTime.utc(2026, 9, 17), agora: agora),
      isFalse,
    );
  });

  test('licença expirada é rejeitada', () {
    final agora = DateTime.utc(2026, 9, 16, 12);

    expect(
      LicencaService.licencaExpirada(
        DateTime.utc(2026, 9, 16, 11, 59),
        agora: agora,
      ),
      isTrue,
    );
  });

  test('retrocesso pequeno do relógio fica dentro da tolerância', () {
    expect(
      LicencaService.retrocessoDeRelogioDetectado(
        agora: DateTime.utc(2026, 9, 16, 11, 56),
        ultimoHorarioObservado: DateTime.utc(2026, 9, 16, 12),
      ),
      isFalse,
    );
  });

  test('retrocesso relevante do relógio é detectado', () {
    expect(
      LicencaService.retrocessoDeRelogioDetectado(
        agora: DateTime.utc(2026, 9, 16, 11),
        ultimoHorarioObservado: DateTime.utc(2026, 9, 16, 12),
      ),
      isTrue,
    );
  });

  test('código de licença adulterado é rejeitado', () async {
    const codigoAdulterado =
        'eyJkZXZpY2VIYXNoIjoiQUJDREVGLTEyMzQifQ.'
        'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

    expect(await LicencaService.validarLicenca(codigoAdulterado), isFalse);
  });
}

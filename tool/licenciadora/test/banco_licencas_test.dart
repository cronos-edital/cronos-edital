import 'package:ferramenta_gerar_licenca/banco_licencas.dart';
import 'package:test/test.dart';

void main() {
  test('rejeita URL PostgreSQL ausente', () async {
    await expectLater(
      BancoLicencas.conectar(databaseUrl: ''),
      throwsA(isA<ArgumentError>()),
    );
  });
}

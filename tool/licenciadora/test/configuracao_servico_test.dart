import 'package:ferramenta_gerar_licenca/configuracao_servico.dart';
import 'package:test/test.dart';

const _databaseUrl = 'postgresql://example.test/db?sslmode=require';

void main() {
  test('rejeita modo de serviço ausente', () {
    expect(
      () => ServiceConfiguration.fromEnvironment({}),
      throwsA(isA<StateError>()),
    );
  });

  test('rejeita modo de serviço desconhecido', () {
    expect(
      () => ServiceConfiguration.fromEnvironment({
        'SERVICE_MODE': 'internal',
        'DATABASE_URL': _databaseUrl,
      }),
      throwsA(isA<StateError>()),
    );
  });

  test('rejeita banco ausente', () {
    expect(
      () => ServiceConfiguration.fromEnvironment({'SERVICE_MODE': 'public'}),
      throwsA(isA<StateError>()),
    );
  });

  test('configura o modo público sem chave de assinatura', () {
    final configuration = ServiceConfiguration.fromEnvironment({
      'SERVICE_MODE': ' public ',
      'DATABASE_URL': ' $_databaseUrl ',
    });

    expect(configuration.mode, ServiceMode.public);
    expect(configuration.databaseUrl, _databaseUrl);
    expect(configuration.signingKey, isNull);
  });

  test('rejeita chave de assinatura no modo público', () {
    expect(
      () => ServiceConfiguration.fromEnvironment({
        'SERVICE_MODE': 'public',
        'DATABASE_URL': _databaseUrl,
        'LICENCA_CHAVE_PRIVADA': 'unexpected',
      }),
      throwsA(isA<StateError>()),
    );
  });

  test('rejeita chave, e-mail ou senha ausentes no modo administrativo', () {
    expect(
      () => ServiceConfiguration.fromEnvironment({
        'SERVICE_MODE': 'admin',
        'DATABASE_URL': _databaseUrl,
        'ADMIN_EMAIL': 'admin@example.test',
        'ADMIN_SENHA': 'senha-segura',
      }),
      throwsA(isA<StateError>()),
    );
    expect(
      () => ServiceConfiguration.fromEnvironment({
        'SERVICE_MODE': 'admin',
        'DATABASE_URL': _databaseUrl,
        'LICENCA_CHAVE_PRIVADA': 'chave',
        'ADMIN_SENHA': 'senha-segura',
      }),
      throwsA(isA<StateError>()),
    );
    expect(
      () => ServiceConfiguration.fromEnvironment({
        'SERVICE_MODE': 'admin',
        'DATABASE_URL': _databaseUrl,
        'LICENCA_CHAVE_PRIVADA': 'chave',
        'ADMIN_EMAIL': 'admin@example.test',
      }),
      throwsA(isA<StateError>()),
    );
  });

  test('configura o modo administrativo com credenciais completas', () {
    final configuration = ServiceConfiguration.fromEnvironment({
      'SERVICE_MODE': 'admin',
      'DATABASE_URL': _databaseUrl,
      'LICENCA_CHAVE_PRIVADA': ' chave ',
      'ADMIN_EMAIL': ' admin@example.test ',
      'ADMIN_SENHA': ' senha-segura ',
    });

    expect(configuration.mode, ServiceMode.admin);
    expect(configuration.signingKey, 'chave');
    expect(configuration.adminEmail, 'admin@example.test');
    expect(configuration.adminPassword, 'senha-segura');
    expect(configuration.requireAdminSigningKey(), 'chave');
  });

  test('configura o modo único com credenciais administrativas', () {
    final configuration = ServiceConfiguration.fromEnvironment({
      'SERVICE_MODE': 'combined',
      'DATABASE_URL': _databaseUrl,
      'LICENCA_CHAVE_PRIVADA': 'chave',
      'ADMIN_EMAIL': 'admin@example.test',
      'ADMIN_SENHA': 'senha-segura',
    });

    expect(configuration.mode, ServiceMode.combined);
    expect(configuration.requireAdminSigningKey(), 'chave');
  });

  test('rejeita segredo administrativo ausente no modo combinado', () {
    for (final missing in const [
      'LICENCA_CHAVE_PRIVADA',
      'ADMIN_EMAIL',
      'ADMIN_SENHA',
    ]) {
      final environment = <String, String>{
        'SERVICE_MODE': 'combined',
        'DATABASE_URL': _databaseUrl,
        'LICENCA_CHAVE_PRIVADA': 'chave',
        'ADMIN_EMAIL': 'admin@example.test',
        'ADMIN_SENHA': 'senha-segura',
      }..remove(missing);

      expect(
        () => ServiceConfiguration.fromEnvironment(environment),
        throwsA(isA<StateError>()),
      );
    }
  });
}

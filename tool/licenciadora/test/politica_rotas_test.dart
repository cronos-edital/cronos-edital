import 'package:ferramenta_gerar_licenca/configuracao_servico.dart';
import 'package:ferramenta_gerar_licenca/politica_rotas.dart';
import 'package:test/test.dart';

void main() {
  test('aceita somente o papel correspondente no login', () {
    expect(acceptsLoginRole(ServiceMode.public, 'USUARIO'), isTrue);
    expect(acceptsLoginRole(ServiceMode.public, 'ADMIN'), isFalse);
    expect(acceptsLoginRole(ServiceMode.admin, 'ADMIN'), isTrue);
    expect(acceptsLoginRole(ServiceMode.admin, 'USUARIO'), isFalse);
  });

  test('expõe recursos públicos somente no modo público', () {
    final catalogo = routeAccessFor(ServiceMode.public, 'GET', '/catalog.json');
    final proxy = routeAccessFor(
      ServiceMode.public,
      'GET',
      '/Pasta/Edital.json',
    );

    expect(catalogo.isPublicResource, isTrue);
    expect(catalogo.requiresSession, isFalse);
    expect(proxy.isPublicResource, isTrue);
    expect(proxy.requiresSession, isFalse);
    expect(
      routeAccessFor(ServiceMode.admin, 'GET', '/catalog.json').isDenied,
      isTrue,
    );
  });

  test('permite rotas de assinante somente no modo público', () {
    final login = routeAccessFor(ServiceMode.public, 'POST', '/api/login');
    final licenca = routeAccessFor(
      ServiceMode.public,
      'GET',
      '/api/minha-licenca',
    );

    expect(login.requiresSession, isFalse);
    expect(licenca.requiresSession, isTrue);
    expect(licenca.allowsRole('USUARIO'), isTrue);
    expect(licenca.allowsRole('ADMIN'), isFalse);
    expect(
      routeAccessFor(ServiceMode.admin, 'POST', '/api/minha-licenca').isDenied,
      isTrue,
    );
  });

  test('permite rotas administrativas somente no modo administrativo', () {
    const adminRoutes = <(String, String)>[
      ('GET', '/api/admin/usuarios'),
      ('POST', '/api/admin/usuarios'),
      ('PATCH', '/api/admin/usuarios/42'),
      ('POST', '/api/admin/usuarios/42/liberar'),
    ];

    for (final route in adminRoutes) {
      final admin = routeAccessFor(ServiceMode.admin, route.$1, route.$2);
      final public = routeAccessFor(ServiceMode.public, route.$1, route.$2);

      expect(admin.requiresSession, isTrue, reason: '$route requer sessão');
      expect(admin.allowsRole('ADMIN'), isTrue, reason: '$route permite admin');
      expect(
        admin.allowsRole('USUARIO'),
        isFalse,
        reason: '$route bloqueia usuário',
      );
      expect(public.isDenied, isTrue, reason: '$route bloqueada no público');
    }
  });

  test('nega APIs desconhecidas antes da verificação de papel', () {
    final access = routeAccessFor(
      ServiceMode.public,
      'GET',
      '/api/admin/export',
    );

    expect(access.isDenied, isTrue);
    expect(access.requiresSession, isFalse);
    expect(access.allowsRole('ADMIN'), isFalse);
  });

  test('mantém as rotas separadas no modo único combinado', () {
    final catalogo = routeAccessFor(
      ServiceMode.combined,
      'GET',
      '/catalog.json',
    );
    final painel = routeAccessFor(
      ServiceMode.combined,
      'GET',
      '/vendor/adminlte/adminlte.min.css',
    );
    final admin = routeAccessFor(
      ServiceMode.combined,
      'GET',
      '/api/admin/usuarios',
    );
    final assinante = routeAccessFor(
      ServiceMode.combined,
      'GET',
      '/api/minha-licenca',
    );

    expect(catalogo.isPublicResource, isTrue);
    expect(painel.isPublicResource, isTrue);
    expect(admin.allowsRole('ADMIN'), isTrue);
    expect(admin.allowsRole('USUARIO'), isFalse);
    expect(assinante.allowsRole('USUARIO'), isTrue);
    expect(assinante.allowsRole('ADMIN'), isFalse);
    expect(acceptsLoginRole(ServiceMode.combined, 'ADMIN'), isTrue);
    expect(acceptsLoginRole(ServiceMode.combined, 'USUARIO'), isTrue);
  });
}

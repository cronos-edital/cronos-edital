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

  test('separa as rotas de fila entre administrador e dispositivo', () {
    final envio = routeAccessFor(
      ServiceMode.combined,
      'POST',
      '/api/admin/usuarios/42/notificacoes-editais',
    );
    final caixa = routeAccessFor(
      ServiceMode.combined,
      'GET',
      '/api/dispositivo/notificacoes-editais',
    );
    final leitura = routeAccessFor(
      ServiceMode.combined,
      'PATCH',
      '/api/dispositivo/notificacoes-editais/7/lida',
    );

    expect(envio.requiresSession, isTrue);
    expect(envio.allowsRole('ADMIN'), isTrue);
    expect(envio.allowsRole('USUARIO'), isFalse);
    expect(caixa.isDeviceNotificationEndpoint, isTrue);
    expect(leitura.isDeviceNotificationEndpoint, isTrue);
    expect(
      routeAccessFor(
        ServiceMode.combined,
        'POST',
        '/api/dispositivo/notificacoes-editais',
      ).isDenied,
      isTrue,
    );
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

  test('exige ADMIN nas novas áreas de configuração e editais', () {
    const rotas = <(String, String)>[
      ('GET', '/api/admin/configuracoes'),
      ('PUT', '/api/admin/configuracoes'),
      ('GET', '/api/admin/editais'),
      ('POST', '/api/admin/editais'),
      ('DELETE', '/api/admin/editais/analista-de-sistemas-1a2b3c'),
      ('PUT', '/api/admin/editais/analista-de-sistemas-1a2b3c'),
    ];

    for (final rota in rotas) {
      final acesso = routeAccessFor(ServiceMode.combined, rota.$1, rota.$2);

      expect(acesso.requiresSession, isTrue, reason: '$rota requer sessão');
      expect(acesso.allowsRole('ADMIN'), isTrue, reason: '$rota permite admin');
      expect(
        acesso.allowsRole('USUARIO'),
        isFalse,
        reason: '$rota bloqueia assinante',
      );
    }
  });

  test('nega exclusão de edital com identificador fora do formato', () {
    for (final caminho in [
      '/api/admin/editais/../usuarios',
      '/api/admin/editais/MAIUSCULO',
      '/api/admin/editais/',
    ]) {
      expect(
        routeAccessFor(ServiceMode.combined, 'DELETE', caminho).isDenied,
        isTrue,
        reason: 'deveria negar $caminho',
      );
    }
  });

  test('permite atualizar os dados do assinante apenas para ADMIN', () {
    final acesso = routeAccessFor(
      ServiceMode.combined,
      'PUT',
      '/api/admin/usuarios/42',
    );

    expect(acesso.requiresSession, isTrue);
    expect(acesso.allowsRole('ADMIN'), isTrue);
    expect(acesso.allowsRole('USUARIO'), isFalse);
    // O assinante não edita a própria conta pelo painel; o `id` do dono não
    // pode virar um `PUT` genérico.
    expect(
      routeAccessFor(
        ServiceMode.public,
        'PUT',
        '/api/admin/usuarios/42',
      ).isDenied,
      isTrue,
    );
  });

  test('aceita cadastro de lead anonimamente em qualquer modo', () {
    for (final modo in ServiceMode.values) {
      final acesso = routeAccessFor(modo, 'POST', '/api/leads');

      expect(acesso.isDenied, isFalse, reason: '$modo deveria aceitar leads');
      expect(acesso.requiresSession, isFalse);
    }
  });

  test('exige ADMIN para consultar ou exportar leads', () {
    for (final rota in <(String, String)>[
      ('GET', '/api/admin/leads'),
      ('GET', '/api/admin/leads.csv'),
    ]) {
      final admin = routeAccessFor(ServiceMode.combined, rota.$1, rota.$2);
      final publico = routeAccessFor(ServiceMode.public, rota.$1, rota.$2);

      expect(admin.requiresSession, isTrue, reason: '$rota requer sessão');
      expect(admin.allowsRole('ADMIN'), isTrue, reason: '$rota permite admin');
      expect(
        admin.allowsRole('USUARIO'),
        isFalse,
        reason: '$rota bloqueia assinante',
      );
      expect(publico.isDenied, isTrue, reason: '$rota bloqueada no público');
    }
  });

  test('exige ADMIN para a fila de editais candidatos', () {
    for (final rota in <(String, String)>[
      ('GET', '/api/admin/editais-candidatos'),
      ('GET', '/api/admin/editais-candidatos/estatisticas'),
      ('POST', '/api/admin/editais-candidatos/42/aprovar'),
      ('POST', '/api/admin/editais-candidatos/42/rejeitar'),
    ]) {
      final admin = routeAccessFor(ServiceMode.combined, rota.$1, rota.$2);
      final publico = routeAccessFor(ServiceMode.public, rota.$1, rota.$2);

      expect(admin.requiresSession, isTrue, reason: '$rota requer sessão');
      expect(admin.allowsRole('ADMIN'), isTrue, reason: '$rota permite admin');
      expect(
        admin.allowsRole('USUARIO'),
        isFalse,
        reason: '$rota bloqueia assinante',
      );
      expect(publico.isDenied, isTrue, reason: '$rota bloqueada no público');
    }
    // Sem dígitos no id não deve casar com a rota de ação.
    expect(
      routeAccessFor(
        ServiceMode.combined,
        'POST',
        '/api/admin/editais-candidatos/abc/aprovar',
      ).isDenied,
      isTrue,
    );
  });

  test('cota premium gratuita é anônima em qualquer modo', () {
    for (final modo in ServiceMode.values) {
      final listagem = routeAccessFor(
        modo,
        'GET',
        '/api/editais-premium-gratis',
      );
      final consultaCota = routeAccessFor(modo, 'GET', '/api/premium/cota');
      final consumirCota = routeAccessFor(modo, 'POST', '/api/premium/cota');

      for (final acesso in [listagem, consultaCota, consumirCota]) {
        expect(acesso.isDenied, isFalse, reason: '$modo não deveria bloquear');
        expect(acesso.requiresSession, isFalse, reason: '$modo é anônimo');
        expect(acesso.isPublicResource, isFalse);
      }
    }
  });
}

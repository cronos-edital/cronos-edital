import 'configuracao_servico.dart';

class RouteAccess {
  const RouteAccess._({
    required this.isPublicResource,
    required this.requiresSession,
    required this._allowedRoles,
    required this.isDenied,
    required this.isDeviceNotificationEndpoint,
  });

  const RouteAccess.publicResource()
    : this._(
        isPublicResource: true,
        requiresSession: false,
        allowedRoles: const {},
        isDenied: false,
        isDeviceNotificationEndpoint: false,
      );

  const RouteAccess.anonymous()
    : this._(
        isPublicResource: false,
        requiresSession: false,
        allowedRoles: const {},
        isDenied: false,
        isDeviceNotificationEndpoint: false,
      );

  const RouteAccess.authenticated(Set<String> allowedRoles)
    : this._(
        isPublicResource: false,
        requiresSession: true,
        allowedRoles: allowedRoles,
        isDenied: false,
        isDeviceNotificationEndpoint: false,
      );

  const RouteAccess.deviceNotification()
    : this._(
        isPublicResource: false,
        requiresSession: false,
        allowedRoles: const {},
        isDenied: false,
        isDeviceNotificationEndpoint: true,
      );

  const RouteAccess.denied()
    : this._(
        isPublicResource: false,
        requiresSession: false,
        allowedRoles: const {},
        isDenied: true,
        isDeviceNotificationEndpoint: false,
      );

  final bool isPublicResource;
  final bool requiresSession;
  final Set<String> _allowedRoles;
  final bool isDenied;
  final bool isDeviceNotificationEndpoint;

  bool allowsRole(String role) => _allowedRoles.contains(role);
}

bool acceptsLoginRole(ServiceMode mode, String role) => switch (mode) {
  ServiceMode.public => role == 'USUARIO',
  ServiceMode.admin => role == 'ADMIN',
  ServiceMode.combined => role == 'USUARIO' || role == 'ADMIN',
};

RouteAccess routeAccessFor(ServiceMode mode, String method, String path) {
  if (method == 'POST' && (path == '/api/login' || path == '/api/logout')) {
    return const RouteAccess.anonymous();
  }
  if (method == 'GET' && path == '/api/me') {
    return const RouteAccess.anonymous();
  }
  if (method == 'POST' && path == '/api/leads') {
    return const RouteAccess.anonymous();
  }
  if (method == 'GET' && path == '/api/editais-premium-gratis') {
    return const RouteAccess.anonymous();
  }
  if ((method == 'GET' || method == 'POST') && path == '/api/premium/cota') {
    return const RouteAccess.anonymous();
  }

  if (mode == ServiceMode.public || mode == ServiceMode.combined) {
    if (method == 'GET' && !path.startsWith('/api/')) {
      return const RouteAccess.publicResource();
    }
    if ((method == 'GET' || method == 'POST') && path == '/api/minha-licenca') {
      return const RouteAccess.authenticated({'USUARIO'});
    }
    if (method == 'GET' && path == '/api/meus-editais-premium') {
      return mode == ServiceMode.public
          ? const RouteAccess.authenticated({'USUARIO'})
          : const RouteAccess.authenticated({'USUARIO', 'ADMIN'});
    }
    if ((method == 'GET' && path == '/api/dispositivo/notificacoes-editais') ||
        (method == 'PATCH' && _leituraDeNotificacao(path))) {
      return const RouteAccess.deviceNotification();
    }
    if (mode == ServiceMode.public) return const RouteAccess.denied();
  }

  if (mode == ServiceMode.admin && method == 'GET' && path == '/catalog.json') {
    return const RouteAccess.denied();
  }

  if (method == 'GET' && !path.startsWith('/api/')) {
    return const RouteAccess.anonymous();
  }
  if ((method == 'GET' || method == 'POST') && path == '/api/admin/usuarios') {
    return const RouteAccess.authenticated({'ADMIN'});
  }
  if (method == 'GET' && path == '/api/admin/configuracoes') {
    return const RouteAccess.authenticated({'ADMIN'});
  }
  if (method == 'PUT' && path == '/api/admin/configuracoes') {
    return const RouteAccess.authenticated({'ADMIN'});
  }
  if (method == 'GET' && path == '/api/admin/editais') {
    return const RouteAccess.authenticated({'ADMIN'});
  }
  if (method == 'POST' && path == '/api/admin/editais') {
    return const RouteAccess.authenticated({'ADMIN'});
  }
  if (method == 'DELETE' && _edital(path)) {
    return const RouteAccess.authenticated({'ADMIN'});
  }
  if (method == 'PUT' && _edital(path)) {
    return const RouteAccess.authenticated({'ADMIN'});
  }
  if (method == 'PATCH' && _idDeUsuario(path)) {
    return const RouteAccess.authenticated({'ADMIN'});
  }
  if (method == 'PUT' && _idDeUsuario(path)) {
    return const RouteAccess.authenticated({'ADMIN'});
  }
  if (method == 'POST' && _liberacaoDeUsuario(path)) {
    return const RouteAccess.authenticated({'ADMIN'});
  }
  if (method == 'POST' && _envioDeNotificacao(path)) {
    return const RouteAccess.authenticated({'ADMIN'});
  }
  if (method == 'GET' && path == '/api/meus-editais-premium') {
    return const RouteAccess.authenticated({'ADMIN'});
  }
  if (method == 'GET' &&
      (path == '/api/admin/leads' || path == '/api/admin/leads.csv')) {
    return const RouteAccess.authenticated({'ADMIN'});
  }
  if (method == 'GET' && path == '/api/admin/editais-candidatos') {
    return const RouteAccess.authenticated({'ADMIN'});
  }
  if (method == 'GET' && path == '/api/admin/editais-candidatos/estatisticas') {
    return const RouteAccess.authenticated({'ADMIN'});
  }
  if (method == 'POST' && _acaoCandidato(path)) {
    return const RouteAccess.authenticated({'ADMIN'});
  }
  return const RouteAccess.denied();
}

bool _idDeUsuario(String path) =>
    RegExp(r'^/api/admin/usuarios/[0-9]+$').hasMatch(path);

bool _liberacaoDeUsuario(String path) =>
    RegExp(r'^/api/admin/usuarios/[0-9]+/liberar$').hasMatch(path);

bool _envioDeNotificacao(String path) =>
    RegExp(r'^/api/admin/usuarios/[0-9]+/notificacoes-editais$').hasMatch(path);

bool _leituraDeNotificacao(String path) => RegExp(
  r'^/api/dispositivo/notificacoes-editais/[0-9]+/lida$',
).hasMatch(path);

/// `true` para `/api/admin/editais/<id>` com identificador de edital.
bool _edital(String path) =>
    RegExp(r'^/api/admin/editais/[a-z0-9-]+$').hasMatch(path);

/// `true` para `/api/admin/editais-candidatos/<id>/aprovar` ou `/rejeitar`.
bool _acaoCandidato(String path) => RegExp(
  r'^/api/admin/editais-candidatos/[0-9]+/(aprovar|rejeitar)$',
).hasMatch(path);

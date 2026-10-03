enum ServiceMode { public, admin, combined }

class ServiceConfiguration {
  const ServiceConfiguration._({
    required this.mode,
    required this.databaseUrl,
    required this.adminEmail,
    required this.adminPassword,
    required this.signingKey,
  });

  final ServiceMode mode;
  final String databaseUrl;
  final String? adminEmail;
  final String? adminPassword;
  final String? signingKey;

  factory ServiceConfiguration.fromEnvironment(
    Map<String, String> environment,
  ) {
    final rawMode = _required(environment, 'SERVICE_MODE').toLowerCase();
    final mode = switch (rawMode) {
      'public' => ServiceMode.public,
      'admin' => ServiceMode.admin,
      'combined' => ServiceMode.combined,
      _ => throw StateError('SERVICE_MODE deve ser public, admin ou combined.'),
    };
    final databaseUrl = _required(environment, 'DATABASE_URL');
    final signingKey = _optional(environment, 'LICENCA_CHAVE_PRIVADA');

    if (mode == ServiceMode.public) {
      if (signingKey != null) {
        throw StateError(
          'LICENCA_CHAVE_PRIVADA não pode ser configurada no modo público.',
        );
      }
      return ServiceConfiguration._(
        mode: mode,
        databaseUrl: databaseUrl,
        adminEmail: null,
        adminPassword: null,
        signingKey: null,
      );
    }

    return ServiceConfiguration._(
      mode: mode,
      databaseUrl: databaseUrl,
      adminEmail: _required(environment, 'ADMIN_EMAIL'),
      adminPassword: _required(environment, 'ADMIN_SENHA'),
      signingKey:
          signingKey ??
          (throw StateError('LICENCA_CHAVE_PRIVADA não foi configurada.')),
    );
  }

  String requireAdminSigningKey() {
    if (mode == ServiceMode.public || signingKey == null) {
      throw StateError('LICENCA_CHAVE_PRIVADA não foi configurada.');
    }
    return signingKey!;
  }
}

String _required(Map<String, String> environment, String name) =>
    _optional(environment, name) ??
    (throw StateError('$name não foi configurada.'));

String? _optional(Map<String, String> environment, String name) {
  final value = environment[name]?.trim();
  return value == null || value.isEmpty ? null : value;
}

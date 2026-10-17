class AdminEndpoint {
  AdminEndpoint._();

  // Definir no build: --dart-define=CRONOS_ADMIN_ORIGIN=https://admin.example.com
  // Sem configuração explícita, preserva o destino de produção atual.
  static const String _configuredOrigin = String.fromEnvironment(
    'CRONOS_ADMIN_ORIGIN',
    defaultValue: 'https://cronoseditais.vercel.app',
  );

  static Uri get canonical =>
      validar(_configuredOrigin, canonicalOrigin: _configuredOrigin);

  static Uri validar(String value, {String? canonicalOrigin}) {
    final expected = canonicalOrigin ?? _configuredOrigin;
    final uri = Uri.tryParse(expected);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        uri.path.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        value != expected) {
      throw const FormatException('A origem administrativa não é permitida.');
    }
    return uri;
  }
}

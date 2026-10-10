class AdminEndpoint {
  AdminEndpoint._();

  static final Uri canonical = Uri.parse('https://cronoseditais.vercel.app');

  static Uri validar(String value) {
    if (value != canonical.toString()) {
      throw const FormatException('A origem administrativa não é permitida.');
    }
    return canonical;
  }
}

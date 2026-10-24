class AdminEndpoint {
  AdminEndpoint._();

  static final Uri canonical = Uri.parse('https://admin.tapiocageek.com.br');

  static Uri validar(String value) {
    if (value != canonical.toString()) {
      throw const FormatException('A origem administrativa não é permitida.');
    }
    return canonical;
  }
}

final RegExp _idEditalRegExp = RegExp(r'^[a-z0-9][a-z0-9_-]{0,127}$');

/// Retorna o identificador de edital de um link recebido pelo aplicativo.
///
/// Formato aceito: `cronoseditais://premium?id=<id>`.
String? editalPremiumDoLink(Uri uri) {
  if (uri.scheme != 'cronoseditais' || uri.host != 'premium') return null;
  final id = uri.queryParameters['id']?.trim().toLowerCase();
  if (id == null || !_idEditalRegExp.hasMatch(id)) return null;
  return id;
}

/// Duplicidade encontrada ao importar um documento apontado.
class Duplicidade {
  const Duplicidade({required this.recurso, required this.exata});

  /// Item da Biblioteca que já representa o arquivo.
  final Map<String, dynamic> recurso;

  /// `true`: mesmo endereço. `false`: mesmo nome e tamanho (provável).
  final bool exata;
}

/// Decide se um documento que está sendo importado já existe na Biblioteca.
/// Compara só endereço e nome+tamanho; nunca lê o conteúdo.
class DuplicidadeRecursos {
  static String _nome(String s) => s.trim().toLowerCase();

  static Duplicidade? procurar(
    Iterable<Map<String, dynamic>> recursos, {
    required String uri,
    required String nome,
    required int tamanho,
  }) {
    final comUri = [
      for (final r in recursos)
        if ((r['caminhoLocal'] ?? '').toString().startsWith('content://')) r,
    ];
    for (final r in comUri) {
      if (r['caminhoLocal'].toString() == uri) {
        return Duplicidade(recurso: r, exata: true);
      }
    }
    if (tamanho <= 0) return null;
    for (final r in comUri) {
      final tam = (r['tamanhoBytes'] as num?)?.toInt() ?? 0;
      if (tam == tamanho &&
          _nome((r['nome'] ?? '').toString()) == _nome(nome)) {
        return Duplicidade(recurso: r, exata: false);
      }
    }
    return null;
  }
}

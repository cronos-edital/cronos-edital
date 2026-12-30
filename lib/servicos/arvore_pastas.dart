/// Árvore de pastas da Biblioteca, calculada a partir da lista plana de
/// registros (`id`, `nome`, `paiId`). Tolera dados ruins vindos da
/// sincronização: pai inexistente ou ciclo viram pasta da raiz.
class ArvorePastas {
  ArvorePastas(Iterable<Map<String, dynamic>> pastas)
    : _porId = {for (final p in pastas) p['id'].toString(): p} {
    for (final id in _porId.keys) {
      _pai[id] = _calcularPai(id);
    }
  }

  static const int profundidadeMaxima = 5;

  final Map<String, Map<String, dynamic>> _porId;
  final Map<String, String?> _pai = {};

  static String normalizar(String s) {
    const de = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
    const para = 'aaaaaeeeeiiiiooooouuuucn';
    var r = s.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');
    for (var i = 0; i < de.length; i++) {
      r = r.replaceAll(de[i], para[i]);
    }
    return r;
  }

  String? _paiBruto(String id) {
    final v = _porId[id]?['paiId']?.toString();
    return (v == null || v.isEmpty) ? null : v;
  }

  /// Pai válido: existe e subir a partir dele não passa de novo por [id].
  /// Ciclos que não incluem [id] (um ancestral ruim) não invalidam o pai.
  String? _calcularPai(String id) {
    final bruto = _paiBruto(id);
    if (bruto == null || !_porId.containsKey(bruto)) return null;
    final vistos = <String>{};
    String? atual = bruto;
    while (atual != null && _porId.containsKey(atual)) {
      if (atual == id) return null;
      if (!vistos.add(atual)) break; // ciclo alheio: id só pendura nele
      atual = _paiBruto(atual);
    }
    return bruto;
  }

  bool existe(String id) => _porId.containsKey(id);

  Map<String, dynamic>? pasta(String id) => _porId[id];

  String? paiEfetivo(String id) => _pai[id];

  List<Map<String, dynamic>> filhos(String? paiId) {
    final r = [
      for (final id in _porId.keys)
        if (_pai[id] == paiId) _porId[id]!,
    ];
    r.sort(
      (a, b) => normalizar(
        (a['nome'] ?? '').toString(),
      ).compareTo(normalizar((b['nome'] ?? '').toString())),
    );
    return r;
  }

  /// Da raiz até [id], inclusive. Em ciclo, para ao repetir.
  List<Map<String, dynamic>> caminho(String id) {
    final r = <Map<String, dynamic>>[];
    final vistos = <String>{};
    String? atual = id;
    while (atual != null && _porId.containsKey(atual) && vistos.add(atual)) {
      r.insert(0, _porId[atual]!);
      atual = _pai[atual];
    }
    return r;
  }

  /// 1 para pasta na raiz.
  int profundidade(String id) => caminho(id).length;

  Set<String> descendentes(String id) {
    final r = <String>{};
    final fila = [id];
    while (fila.isNotEmpty) {
      final atual = fila.removeLast();
      for (final f in filhos(atual)) {
        final fid = f['id'].toString();
        if (r.add(fid)) fila.add(fid);
      }
    }
    return r;
  }

  /// Quantos níveis a subárvore de [id] ocupa (a própria pasta conta 1).
  int alturaSubarvore(String id) {
    var maior = 0;
    for (final d in descendentes(id)) {
      final n = profundidade(d) - profundidade(id);
      if (n > maior) maior = n;
    }
    return maior + 1;
  }

  /// Já existe pasta irmã (mesmo pai) com este nome?
  bool nomeEmUso(String nome, String? paiId, {String? ignorar}) {
    final alvo = normalizar(nome);
    return filhos(paiId).any(
      (f) =>
          f['id'].toString() != ignorar &&
          normalizar((f['nome'] ?? '').toString()) == alvo,
    );
  }

  /// Vale criar uma pasta nova dentro de [paiId]?
  bool podeCriarEm(String? paiId) =>
      paiId == null || profundidade(paiId) < profundidadeMaxima;

  /// Vale mover [id] para dentro de [novoPaiId] (`null` = raiz)?
  bool podeMover(String id, String? novoPaiId) {
    if (novoPaiId == null) return true;
    if (novoPaiId == id || descendentes(id).contains(novoPaiId)) return false;
    return profundidade(novoPaiId) + alturaSubarvore(id) <= profundidadeMaxima;
  }

  String? _pastaDe(Map<String, dynamic> item) {
    final v = item['pastaId']?.toString();
    return (v == null || v.isEmpty || !_porId.containsKey(v)) ? null : v;
  }

  /// Itens que estão diretamente em [pastaId] (`null` = raiz, inclui os que
  /// apontam para pasta inexistente).
  List<Map<String, dynamic>> itensDiretos(
    String? pastaId,
    Iterable<Map<String, dynamic>> itens,
  ) => [
    for (final i in itens)
      if (_pastaDe(i) == pastaId) i,
  ];

  /// Itens da pasta e de todas as subpastas.
  int contarItens(String pastaId, Iterable<Map<String, dynamic>> itens) {
    final ids = {pastaId, ...descendentes(pastaId)};
    return itens.where((i) {
      final p = _pastaDe(i);
      return p != null && ids.contains(p);
    }).length;
  }
}

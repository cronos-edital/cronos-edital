/// Dados gerais de um edital vindos do JSON de importação:
/// `{"orgao": …, "banca": …, "cargo": …, "salario": …, "materias": […]}`.
///
/// Todos os campos são opcionais; o que não vier fica `null`.
class CabecalhoEditalJson {
  const CabecalhoEditalJson({this.nome, this.banca, this.cargo, this.salario});

  final String? nome;
  final String? banca;
  final String? cargo;
  final String? salario;

  static String? _texto(Map m, List<String> chaves) {
    for (final c in chaves) {
      final v = m[c];
      if (v == null || v is Map || v is List) continue;
      final s = v.toString().trim();
      if (s.isNotEmpty) return s;
    }
    return null;
  }

  static CabecalhoEditalJson doJson(Object? json) {
    if (json is! Map) return const CabecalhoEditalJson();
    return CabecalhoEditalJson(
      nome: _texto(json, [
        'orgao',
        'órgão',
        'nome',
        'concurso',
        'instituicao',
        'instituição',
      ]),
      banca: _texto(json, ['banca']),
      cargo: _texto(json, ['cargo', 'area', 'área']),
      salario: _texto(json, [
        'salario',
        'salário',
        'remuneracao',
        'remuneração',
      ]),
    );
  }
}

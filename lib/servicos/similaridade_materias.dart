/// Motor puro (sem I/O) de similaridade entre matérias de editais.
///
/// Prioriza PRECISÃO: uma sugestão errada une tempo de estudo e progresso de
/// matérias diferentes, então só sugerimos quando há evidência forte.
///
/// Sinais combinados:
/// 1. Nome canônico (sem acento/pontuação, com sinônimos e abreviações —
///    "Língua Portuguesa" == "Português", "Dir. Const." == "Direito
///    Constitucional") comparado por conjunto de termos, com tolerância a
///    erros de digitação (Damerau-Levenshtein por termo).
/// 2. Sobreposição de tópicos (cada tópico comparado por conjunto de termos).
/// 3. Salvaguardas: termos discriminantes divergentes (civil x penal),
///    subconjuntos (Matemática x Matemática Financeira) e nomes genéricos
///    ("Legislação Específica") exigem confirmação pelos tópicos.
class SimilaridadeMaterias {
  SimilaridadeMaterias._();

  /// Pontuação mínima para sugerir um vínculo.
  static const double limiarSugestao = 0.75;

  /// A partir daqui a sugestão é rotulada como "alta confiança".
  static const double limiarAltaConfianca = 0.9;

  /// Mínimo de tópicos em cada matéria para os tópicos contarem como evidência.
  static const int minTopicosEvidencia = 3;

  static const _comAcento =
      'ÀÁÂÃÄÅàáâãäåÒÓÔÕÖØòóôõöøÈÉÊËèéêëÇçÌÍÎÏìíîïÙÚÛÜùúûüÑñÝýÿ';
  static const _semAcento =
      'AAAAAAaaaaaaOOOOOOooooooEEEEeeeeCcIIIIiiiiUUUUuuuuNnYyy';

  static const _stopwords = {
    'de',
    'da',
    'do',
    'das',
    'dos',
    'e',
    'em',
    'para',
    'a',
    'o',
    'as',
    'os',
    'no',
    'na',
    'nos',
    'nas',
    'com',
    'ao',
    'aos',
    'por',
    'sobre',
    'ou',
    'un',
  };

  /// Palavras de "enchimento" que não identificam o assunto.
  static const _enchimento = {
    'nocoes',
    'nocao',
    'conhecimentos',
    'conhecimento',
    'basico',
    'basica',
    'basicos',
    'basicas',
    'fundamentos',
    'nivel',
    'geral',
    'introducao',
  };

  /// Substituições de frases inteiras, aplicadas antes de separar os termos.
  static const _frases = <String, String>{
    'lingua portuguesa': 'portugues',
    'lingua portugues': 'portugues',
    'raciocinio logico matematico': 'raciocinio logico',
    'raciocinio logico quantitativo': 'raciocinio logico',
    'raciocinio logico e matematico': 'raciocinio logico',
    'raciocinio logico e quantitativo': 'raciocinio logico',
    'raciocinio logico analitico': 'raciocinio logico',
    'rlm': 'raciocinio logico',
    'direitos humanos': 'direitoshumanos',
    'dir humanos': 'direitoshumanos',
  };

  /// Frases removidas só de NOMES DE MATÉRIA (em tópicos elas são conteúdo).
  static const _frasesSoMateria = <String>[
    'compreensao e interpretacao de textos',
    'compreensao e interpretacao de texto',
    'interpretacao de textos',
    'interpretacao de texto',
  ];

  /// Sinônimos/abreviações por termo.
  static const _termos = <String, String>{
    'portuguesa': 'portugues',
    'port': 'portugues',
    'dir': 'direito',
    'direitos': 'direito',
    'const': 'constitucional',
    'constit': 'constitucional',
    'adm': 'administrativo',
    'admin': 'administrativo',
    'administrativa': 'administrativo',
    'proc': 'processual',
    'trib': 'tributario',
    'info': 'informatica',
    'inform': 'informatica',
    'mat': 'matematica',
    'matematico': 'matematica',
    'atualidade': 'atualidades',
    'ingles': 'ingles',
    'legisl': 'legislacao',
  };

  /// Nomes tão genéricos que só valem como evidência com tópicos em comum.
  static const _nomesGenericos = {
    'legislacao especifica',
    'legislacao',
    'especificos',
    'especifico',
    'gerais',
    'legislacao institucional',
    'nocoes gerais',
    'diversos',
    'outros',
  };

  static String semAcentos(String entrada) {
    final sb = StringBuffer();
    for (final unidade in entrada.runes) {
      final c = String.fromCharCode(unidade);
      final i = _comAcento.indexOf(c);
      sb.write(i >= 0 ? _semAcento[i] : c);
    }
    return sb.toString();
  }

  /// Texto em minúsculas, sem acento nem pontuação, termos separados por 1 espaço.
  static String _limpar(String s) =>
      semAcentos(s).toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

  static String _singular(String t) {
    if (t.length > 4 && t.endsWith('s') && !t.endsWith('ss')) {
      return t.substring(0, t.length - 1);
    }
    return t;
  }

  /// Termos canônicos de um nome de matéria.
  static List<String> termosDeNome(String nome, {bool materia = false}) {
    var s = ' ${_limpar(nome)} ';
    if (materia) {
      for (final f in _frasesSoMateria) {
        s = s.replaceAll(' $f ', ' ');
      }
    }
    _frases.forEach((k, v) => s = s.replaceAll(' $k ', ' $v '));
    final todos = <String>[];
    for (final bruto in s.trim().split(RegExp(r'\s+'))) {
      if (bruto.isEmpty || _stopwords.contains(bruto)) continue;
      if (RegExp(r'^\d+$').hasMatch(bruto)) continue; // numeração
      todos.add(_termos[bruto] ?? bruto);
    }
    final semEnchimento = todos.where((t) => !_enchimento.contains(t)).toList();
    final resultado = (semEnchimento.isEmpty ? todos : semEnchimento)
        .map(_singular)
        .toList();
    return resultado.toSet().toList()..sort();
  }

  /// Chave canônica de um nome (útil para comparar tópicos iguais).
  static String chaveCanonica(String nome) => termosDeNome(nome).join(' ');

  /// Distância de Damerau-Levenshtein (transposição adjacente conta 1).
  static int _distancia(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    final d = List.generate(a.length + 1, (_) => List.filled(b.length + 1, 0));
    for (var i = 0; i <= a.length; i++) {
      d[i][0] = i;
    }
    for (var j = 0; j <= b.length; j++) {
      d[0][j] = j;
    }
    for (var i = 1; i <= a.length; i++) {
      for (var j = 1; j <= b.length; j++) {
        final custo = a[i - 1] == b[j - 1] ? 0 : 1;
        var v = [
          d[i - 1][j] + 1,
          d[i][j - 1] + 1,
          d[i - 1][j - 1] + custo,
        ].reduce((x, y) => x < y ? x : y);
        if (i > 1 &&
            j > 1 &&
            a[i - 1] == b[j - 2] &&
            a[i - 2] == b[j - 1] &&
            d[i - 2][j - 2] + 1 < v) {
          v = d[i - 2][j - 2] + 1;
        }
        d[i][j] = v;
      }
    }
    return d[a.length][b.length];
  }

  static bool _termosIguais(String a, String b) {
    if (a == b) return true;
    if (a.length < 6 || b.length < 6) return false;
    final maior = a.length > b.length ? a.length : b.length;
    return 1 - _distancia(a, b) / maior >= 0.85;
  }

  /// Casa termos de [a] com [b] (1 para 1). Retorna a quantidade casada.
  static int _casar(List<String> a, List<String> b) {
    final usados = <int>{};
    var casados = 0;
    for (final t in a) {
      for (var j = 0; j < b.length; j++) {
        if (usados.contains(j)) continue;
        if (_termosIguais(t, b[j])) {
          usados.add(j);
          casados++;
          break;
        }
      }
    }
    return casados;
  }

  /// Pontuação (0..1) apenas pelo nome.
  static _NomeScore _compararNomes(String nomeA, String nomeB) {
    final a = termosDeNome(nomeA, materia: true);
    final b = termosDeNome(nomeB, materia: true);
    if (a.isEmpty || b.isEmpty) return const _NomeScore(0, false);
    final casados = _casar(a, b);
    final dice = 2 * casados / (a.length + b.length);
    final iguais = casados == a.length && casados == b.length;
    if (iguais) return const _NomeScore(1.0, true);
    final sobraA = a.length - casados;
    final sobraB = b.length - casados;
    if (sobraA > 0 && sobraB > 0) {
      // Cada lado tem termo exclusivo (civil x penal): conteúdo distinto.
      return _NomeScore(dice < 0.5 ? dice : 0.5, false);
    }
    // Um nome é subconjunto do outro (Matemática x Matemática Financeira).
    return _NomeScore(dice < 0.6 ? dice : 0.6, false);
  }

  /// Casa tópicos entre as duas matérias; retorna quantos têm correspondente.
  static int _topicosEmComum(List<String> ta, List<String> tb) {
    final a = [for (final t in ta) termosDeNome(t)]
      ..removeWhere((t) => t.isEmpty);
    final b = [for (final t in tb) termosDeNome(t)]
      ..removeWhere((t) => t.isEmpty);
    final usados = <int>{};
    var casados = 0;
    for (final x in a) {
      var melhor = -1;
      var melhorDice = 0.0;
      for (var j = 0; j < b.length; j++) {
        if (usados.contains(j)) continue;
        final c = _casar(x, b[j]);
        final dice = 2 * c / (x.length + b[j].length);
        if (dice > melhorDice) {
          melhorDice = dice;
          melhor = j;
        }
      }
      if (melhor >= 0 && melhorDice >= 0.8) {
        usados.add(melhor);
        casados++;
      }
    }
    return casados;
  }

  static int _distintos(List<String> topicos) {
    return {
      for (final t in topicos) chaveCanonica(t),
    }.where((e) => e.isNotEmpty).length;
  }

  /// Compara duas matérias. Simétrico.
  static SimilaridadeResultado comparar({
    required String nomeA,
    required List<String> topicosA,
    required String nomeB,
    required List<String> topicosB,
  }) {
    final n = _compararNomes(nomeA, nomeB);
    final totalA = _distintos(topicosA);
    final totalB = _distintos(topicosB);
    final temEvidencia =
        totalA >= minTopicosEvidencia && totalB >= minTopicosEvidencia;
    final generico =
        _nomesGenericos.contains(chaveCanonica(nomeA)) ||
        _nomesGenericos.contains(chaveCanonica(nomeB)) ||
        _nomesGenericos.contains(_limpar(nomeA)) ||
        _nomesGenericos.contains(_limpar(nomeB));

    if (!temEvidencia) {
      // Sem tópicos suficientes só aceitamos nomes equivalentes, e não genéricos.
      var score = n.equivalente ? 0.92 : n.valor * 0.9;
      if (generico) score = score < 0.5 ? score : 0.5;
      return SimilaridadeResultado(
        score: score,
        nome: n.valor,
        topico: null,
        topicosEmComum: 0,
        totalA: totalA,
        totalB: totalB,
        motivo: n.equivalente
            ? 'Nomes equivalentes (sem tópicos para confirmar)'
            : 'Nomes parecidos (sem tópicos para confirmar)',
      );
    }

    final comum = _topicosEmComum(topicosA, topicosB);
    final menor = totalA < totalB ? totalA : totalB;
    final dice = 2 * comum / (totalA + totalB);
    final overlap = comum / menor;
    final topico = 0.5 * dice + 0.5 * overlap;

    double score;
    if (n.equivalente) {
      score = 0.6 + 0.4 * topico;
      if (generico && topico < 0.5) score = score < 0.5 ? score : 0.5;
    } else {
      score = 0.5 * n.valor + 0.5 * topico;
      // Nomes distintos, mas conteúdo praticamente idêntico.
      if (comum >= 5 && topico >= 0.8 && n.valor >= 0.0) {
        final forte = 0.8 + 0.2 * topico;
        if (forte > score) score = forte;
      }
      // Nomes quase iguais com tópicos sem relação: forte indício contrário.
      if (topico < 0.15) score = score * 0.6;
    }
    if (score > 1) score = 1;

    final motivoNome = n.equivalente
        ? 'Nomes equivalentes'
        : (n.valor >= 0.5 ? 'Nomes parecidos' : 'Nomes diferentes');
    return SimilaridadeResultado(
      score: score,
      nome: n.valor,
      topico: topico,
      topicosEmComum: comum,
      totalA: totalA,
      totalB: totalB,
      motivo:
          '$motivoNome · $comum de ${totalA < totalB ? totalA : totalB} '
          'tópicos em comum',
    );
  }

  /// Chave estável e simétrica de um par de matérias.
  static String chavePar(String idA, String idB) =>
      idA.compareTo(idB) <= 0 ? '$idA|$idB' : '$idB|$idA';

  /// Agrupa matérias de editais diferentes em sugestões de vínculo.
  ///
  /// Ligação completa: uma matéria só entra num grupo se for similar (acima
  /// do limiar) a TODAS as de outros vínculos do grupo. Nunca junta duas
  /// matérias do mesmo edital. Matérias já ligadas (mesmo [vinculoId]) formam
  /// um bloco único e só são sugeridas junto de uma matéria nova.
  static List<GrupoSugerido> agrupar(
    List<MateriaParaAgrupar> materias, {
    Set<String> rejeitados = const {},
    double limiar = limiarSugestao,
  }) {
    // Blocos iniciais: matérias com mesmo vinculoId ficam juntas.
    final blocos = <List<MateriaParaAgrupar>>[];
    final porVinculo = <String, List<MateriaParaAgrupar>>{};
    for (final m in materias) {
      final v = m.vinculoId;
      if (v == null || v.isEmpty) {
        blocos.add([m]);
      } else {
        porVinculo
            .putIfAbsent(v, () {
              final l = <MateriaParaAgrupar>[];
              blocos.add(l);
              return l;
            })
            .add(m);
      }
    }
    final jaVinculado = {
      for (final b in blocos)
        if (b.length > 1) b: b.map((m) => m.id).toSet(),
    };

    final cache = <String, SimilaridadeResultado>{};
    SimilaridadeResultado par(MateriaParaAgrupar a, MateriaParaAgrupar b) =>
        cache.putIfAbsent(
          chavePar(a.id, b.id),
          () => comparar(
            nomeA: a.nome,
            topicosA: a.topicos,
            nomeB: b.nome,
            topicosB: b.topicos,
          ),
        );

    bool compativeis(List<MateriaParaAgrupar> x, List<MateriaParaAgrupar> y) {
      final concursosX = x.map((m) => m.concursoId).toSet();
      for (final b in y) {
        if (concursosX.contains(b.concursoId)) return false;
      }
      for (final a in x) {
        for (final b in y) {
          if (rejeitados.contains(chavePar(a.id, b.id))) return false;
          if (par(a, b).score < limiar) return false;
        }
      }
      return true;
    }

    // Candidatos: pares de blocos compatíveis, do mais forte para o mais fraco.
    double forca(List<MateriaParaAgrupar> x, List<MateriaParaAgrupar> y) {
      var soma = 0.0;
      var qtd = 0;
      for (final a in x) {
        for (final b in y) {
          soma += par(a, b).score;
          qtd++;
        }
      }
      return qtd == 0 ? 0 : soma / qtd;
    }

    var mudou = true;
    while (mudou) {
      mudou = false;
      double melhor = -1;
      int bi = -1, bj = -1;
      for (var i = 0; i < blocos.length; i++) {
        for (var j = i + 1; j < blocos.length; j++) {
          if (!compativeis(blocos[i], blocos[j])) continue;
          final f = forca(blocos[i], blocos[j]);
          if (f > melhor) {
            melhor = f;
            bi = i;
            bj = j;
          }
        }
      }
      if (bi >= 0) {
        blocos[bi].addAll(blocos[bj]);
        // Preserva marcação de "já vinculado" do bloco original, se houver.
        final ids = jaVinculado.remove(blocos[bi]);
        final idsJ = jaVinculado.remove(blocos[bj]);
        blocos.removeAt(bj);
        if (ids != null || idsJ != null) {
          jaVinculado[blocos[bi]] = {...?ids, ...?idsJ};
        }
        mudou = true;
      }
    }

    final grupos = <GrupoSugerido>[];
    for (final b in blocos) {
      if (b.length < 2) continue;
      final vinculos = {
        for (final m in b)
          if (m.vinculoId != null && m.vinculoId!.isNotEmpty) m.vinculoId,
      };
      // Já está tudo num único vínculo: nada a sugerir.
      if (vinculos.length == 1 &&
          b.every((m) => m.vinculoId == vinculos.first)) {
        continue;
      }
      final pares = <SimilaridadeResultado>[];
      final concursosDistintos = <String>{};
      for (var i = 0; i < b.length; i++) {
        concursosDistintos.add(b[i].concursoId);
        for (var j = i + 1; j < b.length; j++) {
          pares.add(par(b[i], b[j]));
        }
      }
      final media =
          pares.map((p) => p.score).reduce((x, y) => x + y) / pares.length;
      final minimo = pares.map((p) => p.score).reduce((x, y) => x < y ? x : y);
      final representativo = pares.reduce((x, y) => x.score >= y.score ? x : y);
      grupos.add(
        GrupoSugerido(
          membros: List.unmodifiable(b),
          scoreMedio: media,
          scoreMinimo: minimo,
          motivo: representativo.motivo,
        ),
      );
    }
    grupos.sort((a, b) => b.scoreMedio.compareTo(a.scoreMedio));
    return grupos;
  }
}

class _NomeScore {
  final double valor;
  final bool equivalente;
  const _NomeScore(this.valor, this.equivalente);
}

/// Resultado da comparação entre duas matérias.
class SimilaridadeResultado {
  final double score;
  final double nome;
  final double? topico;
  final int topicosEmComum;
  final int totalA;
  final int totalB;
  final String motivo;

  const SimilaridadeResultado({
    required this.score,
    required this.nome,
    required this.topico,
    required this.topicosEmComum,
    required this.totalA,
    required this.totalB,
    required this.motivo,
  });
}

/// Matéria no formato mínimo que o motor de agrupamento precisa.
class MateriaParaAgrupar {
  final String id;
  final String concursoId;
  final String nome;
  final List<String> topicos;
  final String? vinculoId;

  const MateriaParaAgrupar({
    required this.id,
    required this.concursoId,
    required this.nome,
    required this.topicos,
    this.vinculoId,
  });
}

/// Grupo sugerido pelo motor.
class GrupoSugerido {
  final List<MateriaParaAgrupar> membros;
  final double scoreMedio;
  final double scoreMinimo;
  final String motivo;

  const GrupoSugerido({
    required this.membros,
    required this.scoreMedio,
    required this.scoreMinimo,
    required this.motivo,
  });
}

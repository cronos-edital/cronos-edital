import 'dart:convert';

/// Uma questão de concurso cadastrada manualmente pelo usuário (issue #34).
///
/// Não há fonte licenciada ou gerada automaticamente: o usuário digita ou
/// cola questões de onde já tem assinatura própria (QConcursos, Gran
/// Cursos etc.) -- decisão explícita do dono do produto, pra evitar tanto
/// o custo de licenciamento quanto o risco de violar os termos de uso de
/// terceiros com scraping automatizado.
class Questao {
  const Questao({
    required this.id,
    required this.enunciado,
    required this.alternativas,
    required this.gabarito,
    this.banca = '',
    this.ano = '',
    this.concurso = '',
    this.materia = '',
    this.topico = '',
    this.comentario = '',
    this.createdAt,
  });

  final String id;
  final String banca;
  final String ano;
  final String concurso;
  final String materia;
  final String topico;
  final String enunciado;
  final List<String> alternativas;

  /// Índice (0-based) da alternativa correta em [alternativas].
  final int gabarito;
  final String comentario;
  final DateTime? createdAt;

  factory Questao.fromMapa(Map<String, Object?> linha) {
    final alternativasJson = linha['alternativas'] as String? ?? '[]';
    final alternativas = (jsonDecode(alternativasJson) as List)
        .map((e) => e.toString())
        .toList();
    final createdAtTexto = linha['createdAt'] as String?;
    return Questao(
      id: linha['id'] as String,
      banca: linha['banca'] as String? ?? '',
      ano: linha['ano'] as String? ?? '',
      concurso: linha['concurso'] as String? ?? '',
      materia: linha['materia'] as String? ?? '',
      topico: linha['topico'] as String? ?? '',
      enunciado: linha['enunciado'] as String? ?? '',
      alternativas: alternativas,
      gabarito: (linha['gabarito'] as num?)?.toInt() ?? 0,
      comentario: linha['comentario'] as String? ?? '',
      createdAt: createdAtTexto == null
          ? null
          : DateTime.tryParse(createdAtTexto),
    );
  }

  Map<String, Object?> paraMapa() => {
    'id': id,
    'banca': banca,
    'ano': ano,
    'concurso': concurso,
    'materia': materia,
    'topico': topico,
    'enunciado': enunciado,
    'alternativas': jsonEncode(alternativas),
    'gabarito': gabarito,
    'comentario': comentario,
    'createdAt': (createdAt ?? DateTime.now()).toUtc().toIso8601String(),
  };

  bool get alternativaGabaritoValida =>
      gabarito >= 0 && gabarito < alternativas.length;
}

/// Critério de filtro reutilizável entre a listagem de questões e os
/// cadernos salvos (um caderno é só um filtro nomeado).
class FiltroQuestoes {
  const FiltroQuestoes({
    this.banca = '',
    this.ano = '',
    this.concurso = '',
    this.materia = '',
    this.topico = '',
  });

  final String banca;
  final String ano;
  final String concurso;
  final String materia;
  final String topico;

  bool get vazio =>
      banca.isEmpty &&
      ano.isEmpty &&
      concurso.isEmpty &&
      materia.isEmpty &&
      topico.isEmpty;

  bool combinaCom(Questao questao) {
    if (banca.isNotEmpty && questao.banca != banca) return false;
    if (ano.isNotEmpty && questao.ano != ano) return false;
    if (concurso.isNotEmpty && questao.concurso != concurso) return false;
    if (materia.isNotEmpty && questao.materia != materia) return false;
    if (topico.isNotEmpty && questao.topico != topico) return false;
    return true;
  }

  FiltroQuestoes copyWith({
    String? banca,
    String? ano,
    String? concurso,
    String? materia,
    String? topico,
  }) => FiltroQuestoes(
    banca: banca ?? this.banca,
    ano: ano ?? this.ano,
    concurso: concurso ?? this.concurso,
    materia: materia ?? this.materia,
    topico: topico ?? this.topico,
  );
}

/// Um filtro salvo com nome, pra reabrir depois sem reconfigurar os campos.
class Caderno {
  const Caderno({
    required this.id,
    required this.nome,
    required this.filtro,
    this.createdAt,
  });

  final String id;
  final String nome;
  final FiltroQuestoes filtro;
  final DateTime? createdAt;

  factory Caderno.fromMapa(Map<String, Object?> linha) {
    final createdAtTexto = linha['createdAt'] as String?;
    return Caderno(
      id: linha['id'] as String,
      nome: linha['nome'] as String? ?? '',
      filtro: FiltroQuestoes(
        banca: linha['filtroBanca'] as String? ?? '',
        ano: linha['filtroAno'] as String? ?? '',
        concurso: linha['filtroConcurso'] as String? ?? '',
        materia: linha['filtroMateria'] as String? ?? '',
        topico: linha['filtroTopico'] as String? ?? '',
      ),
      createdAt: createdAtTexto == null
          ? null
          : DateTime.tryParse(createdAtTexto),
    );
  }

  Map<String, Object?> paraMapa() => {
    'id': id,
    'nome': nome,
    'filtroBanca': filtro.banca,
    'filtroAno': filtro.ano,
    'filtroConcurso': filtro.concurso,
    'filtroMateria': filtro.materia,
    'filtroTopico': filtro.topico,
    'createdAt': (createdAt ?? DateTime.now()).toUtc().toIso8601String(),
  };
}

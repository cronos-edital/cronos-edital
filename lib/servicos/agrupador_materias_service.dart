import 'dart:convert';
import '../db/app_storage.dart';
import '../db/database_helper.dart';
import '../log_utils.dart';
import 'similaridade_materias.dart';
import 'vinculo_materias_service.dart';

/// Serviço para agrupar matérias similares entre diferentes editais
/// e sugerir vinculações.
class AgrupadorMateriasService {
  /// [CORREÇÃO] Agora busca os dados da fonte oficial em SQLite (DatabaseHelper)
  static Future<List<MateriaDados>> _obterTodasAsMaterias() async {
    final db = await DatabaseHelper.instance.database;

    // Busca concursos e matérias direto do SQLite
    final concursos = await DatabaseHelper.instance.getConcursos();
    final materiasRaw = await db.query('materias');

    // Tópicos ainda vivem no AppStorage
    final prefs = await AppStorage.getInstance();
    final topicosJson = prefs.getString('ct_topicos');
    List<dynamic> topicos = [];
    if (topicosJson != null && topicosJson.isNotEmpty) {
      try {
        topicos = jsonDecode(topicosJson);
      } catch (e) {
        // Cache de tópicos corrompido: agrupa/compara matérias sem tópicos
        // em vez de travar a tela de vínculos.
        logErroTratado('AgrupadorMateriasService._obterTodasAsMaterias', e);
      }
    }

    final concursoPorId = {
      for (final c in concursos)
        (c['id'] ?? '').toString(): {
          'nome': c['nome'] ?? 'Edital sem nome',
          'banca': c['banca'] ?? 'Banca desconhecida',
        },
    };

    final topicosPorMateriaId = <String, List<String>>{};
    for (final t in topicos) {
      if (t is! Map) continue;
      final materiaId = (t['materiaId'] ?? t['materia_id'] ?? '').toString();
      final nomeTopic =
          (t['nome'] ?? t['titulo'] ?? t['name'] ?? 'Tópico sem nome')
              .toString();
      topicosPorMateriaId.putIfAbsent(materiaId, () => []).add(nomeTopic);
    }

    return materiasRaw.map((m) {
      final id = (m['id'] ?? '').toString();
      final concursoId =
          (m['concursoId'] ?? m['concurso_id'] ?? m['id_concurso'] ?? '')
              .toString();
      final nome = (m['nome'] ?? 'Matéria sem nome').toString();
      final concursoData =
          concursoPorId[concursoId] ??
          {'nome': 'Edital desconhecido', 'banca': '?'};

      return MateriaDados(
        id: id,
        nome: nome,
        concursoId: concursoId,
        concursoNome: concursoData['nome']?.toString() ?? 'Edital desconhecido',
        banca: concursoData['banca']?.toString() ?? '?',
        topicos: topicosPorMateriaId[id] ?? [],
        vinculoId: (m['vinculoId']?.toString().trim().isEmpty ?? true)
            ? null
            : m['vinculoId'].toString(),
      );
    }).toList();
  }

  /// Agrupa matérias equivalentes de editais diferentes e retorna sugestões
  /// de vínculo. Usa nome canônico + sobreposição de tópicos (veja
  /// [SimilaridadeMaterias]); ignora pares que o usuário já rejeitou e o que
  /// já está vinculado.
  static Future<List<GrupoMateriaSimilar>> obterGruposMateriaSimilar({
    double limiarSimilaridade = SimilaridadeMaterias.limiarSugestao,
  }) async {
    final todasMaterias = await _obterTodasAsMaterias();
    if (todasMaterias.isEmpty) return [];

    final rejeitados = await VinculoMateriasService.paresRejeitados();
    final porId = {for (final m in todasMaterias) m.id: m};
    final grupos = SimilaridadeMaterias.agrupar(
      [
        for (final m in todasMaterias)
          MateriaParaAgrupar(
            id: m.id,
            concursoId: m.concursoId,
            nome: m.nome,
            topicos: m.topicos,
            vinculoId: m.vinculoId,
          ),
      ],
      rejeitados: rejeitados,
      limiar: limiarSimilaridade,
    );

    return [
      for (final g in grupos)
        GrupoMateriaSimilar(
          nomePrincipal: porId[g.membros.first.id]!.nome,
          materias: [for (final m in g.membros) porId[m.id]!],
          nivelSimilaridadeMedia: g.scoreMedio,
          nivelSimilaridadeMinimo: g.scoreMinimo,
          motivo: g.motivo,
        ),
    ];
  }

  /// Retorna todas as matérias agrupadas por concurso para visualização
  static Future<Map<String, ConteudoConcurso>> obterMateriasAgrupadas() async {
    final todasMaterias = await _obterTodasAsMaterias();
    final agrupadas = <String, ConteudoConcurso>{};

    for (final materia in todasMaterias) {
      agrupadas.putIfAbsent(
        materia.concursoId,
        () => ConteudoConcurso(
          concursoId: materia.concursoId,
          concursoNome: materia.concursoNome,
          banca: materia.banca,
          materias: [],
        ),
      );

      agrupadas[materia.concursoId]!.materias.add(materia);
    }

    for (final conteudo in agrupadas.values) {
      conteudo.materias.sort((a, b) => a.nome.compareTo(b.nome));
    }

    return agrupadas;
  }

  /// Busca matérias similares a uma matéria específica
  static Future<List<MateriaSimilarResultado>> buscarMateriaSimilar(
    String materiaId, {
    double limiarSimilaridade = SimilaridadeMaterias.limiarSugestao,
  }) async {
    final todasMaterias = await _obterTodasAsMaterias();
    final materia = todasMaterias.firstWhere(
      (m) => m.id == materiaId,
      orElse: () => MateriaDados(
        id: '',
        nome: '',
        concursoId: '',
        concursoNome: '',
        banca: '',
        topicos: [],
      ),
    );

    if (materia.id.isEmpty) return [];

    final similares = <MateriaSimilarResultado>[];

    for (final outraMateria in todasMaterias) {
      if (outraMateria.id == materiaId) continue;

      // Evita cruzar como "similar" uma matéria do MESMO concurso
      if (outraMateria.concursoId == materia.concursoId) continue;

      final similaridade = SimilaridadeMaterias.comparar(
        nomeA: materia.nome,
        topicosA: materia.topicos,
        nomeB: outraMateria.nome,
        topicosB: outraMateria.topicos,
      ).score;

      if (similaridade >= limiarSimilaridade) {
        similares.add(
          MateriaSimilarResultado(
            materia: outraMateria,
            nivelSimilaridade: similaridade,
          ),
        );
      }
    }

    similares.sort(
      (a, b) => b.nivelSimilaridade.compareTo(a.nivelSimilaridade),
    );
    return similares;
  }
}

/// Dados completos de uma matéria
class MateriaDados {
  final String id;
  final String nome;
  final String concursoId;
  final String concursoNome;
  final String banca;
  final List<String> topicos;
  final String? vinculoId;

  MateriaDados({
    required this.id,
    required this.nome,
    required this.concursoId,
    required this.concursoNome,
    required this.banca,
    required this.topicos,
    this.vinculoId,
  });

  String get displayNome => '$nome - $banca $concursoNome';
}

/// Grupo de matérias similares
class GrupoMateriaSimilar {
  final String nomePrincipal;
  final List<MateriaDados> materias;
  final double nivelSimilaridadeMedia;
  final double nivelSimilaridadeMinimo;
  final String motivo;

  GrupoMateriaSimilar({
    required this.nomePrincipal,
    required this.materias,
    required this.nivelSimilaridadeMedia,
    double? nivelSimilaridadeMinimo,
    this.motivo = '',
  }) : nivelSimilaridadeMinimo =
           nivelSimilaridadeMinimo ?? nivelSimilaridadeMedia;

  bool get altaConfianca =>
      nivelSimilaridadeMinimo >= SimilaridadeMaterias.limiarAltaConfianca;

  // Getters seguros dentro do escopo da classe
  String get concursoId => materias.isNotEmpty ? materias.first.concursoId : '';
  String get concursoDestinoId =>
      materias.isNotEmpty ? materias.first.concursoId : '';
  String get concursoDestinoNome =>
      materias.isNotEmpty ? materias.first.concursoNome : '';
  String get percentualSimilaridade =>
      '${(nivelSimilaridadeMedia * 100).toStringAsFixed(0)}%';
}

/// Resultado de busca de matérias similares
class MateriaSimilarResultado {
  final MateriaDados materia;
  final double nivelSimilaridade;

  MateriaSimilarResultado({
    required this.materia,
    required this.nivelSimilaridade,
  });

  String get percentualSimilaridade =>
      '${(nivelSimilaridade * 100).toStringAsFixed(0)}%';
}

/// Conteúdo de um concurso (nome, banca e matérias)
class ConteudoConcurso {
  final String concursoId;
  final String concursoNome;
  final String banca;
  final List<MateriaDados> materias;

  ConteudoConcurso({
    required this.concursoId,
    required this.concursoNome,
    required this.banca,
    required this.materias,
  });

  String get displayNome => '$concursoNome - $banca';
}

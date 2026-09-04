import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Serviço para agrupar matérias similares entre diferentes editais
/// e sugerir vinculações.
class AgrupadorMateriasService {
  /// Calcula a similaridade entre duas strings usando distância de Levenshtein
  /// Retorna um valor entre 0 (sem similaridade) e 1 (idênticas)
  static double _calcularSimilaridade(String str1, String str2) {
    final s1 = str1.toLowerCase().trim();
    final s2 = str2.toLowerCase().trim();

    if (s1 == s2) return 1.0;
    if (s1.isEmpty || s2.isEmpty) return 0.0;

    // Verificar se uma string contém a outra (indicativo de similaridade alta)
    if (s1.contains(s2) || s2.contains(s1)) {
      return 0.85;
    }

    final matriz = List.generate(
      s1.length + 1,
      (_) => List.filled(s2.length + 1, 0),
    );

    for (int i = 0; i <= s1.length; i++) {
      matriz[i][0] = i;
    }
    for (int j = 0; j <= s2.length; j++) {
      matriz[0][j] = j;
    }

    for (int i = 1; i <= s1.length; i++) {
      for (int j = 1; j <= s2.length; j++) {
        final cost = s1[i - 1] == s2[j - 1] ? 0 : 1;
        matriz[i][j] = [
          matriz[i - 1][j] + 1,      // Deleção
          matriz[i][j - 1] + 1,      // Inserção
          matriz[i - 1][j - 1] + cost // Substituição
        ].reduce((a, b) => a < b ? a : b);
      }
    }

    final distancia = matriz[s1.length][s2.length];
    final maxLen = s1.length > s2.length ? s1.length : s2.length;
    return 1.0 - (distancia / maxLen);
  }

  /// Representa uma matéria com seus dados de concurso e tópicos
  static Future<List<MateriaDados>> _obterTodasAsMaterias() async {
    final prefs = await SharedPreferences.getInstance();

    final concursosJson = prefs.getString('ct_concursos') ?? '[]';
    final materiasJson = prefs.getString('ct_materias') ?? '[]';
    final topicosJson = prefs.getString('ct_topicos') ?? '[]';

    final concursos = jsonDecode(concursosJson) as List;
    final materias = jsonDecode(materiasJson) as List;
    final topicos = jsonDecode(topicosJson) as List;

    final concursoPorId = {
      for (final c in concursos)
        (c['id'] ?? '').toString(): {
          'nome': c['nome'] ?? 'Edital sem nome',
          'banca': c['banca'] ?? 'Banca desconhecida',
        }
    };

    final topicosPorMateriaId = <String, List<String>>{};
    for (final t in topicos) {
      final materiaId = (t['materiaId'] ?? t['materia_id'] ?? '').toString();
      final nomeTopic = (t['nome'] ?? t['name'] ?? 'Tópico sem nome').toString();
      topicosPorMateriaId.putIfAbsent(materiaId, () => []).add(nomeTopic);
    }

    return materias.map((m) {
      final id = (m['id'] ?? '').toString();
      final concursoId = (m['concursoId'] ?? m['concurso_id'] ?? m['id_concurso'] ?? '').toString();
      final nome = (m['nome'] ?? 'Matéria sem nome').toString();
      final concursoData = concursoPorId[concursoId] ?? {'nome': 'Edital desconhecido', 'banca': '?'};

      return MateriaDados(
        id: id,
        nome: nome,
        concursoId: concursoId,
        concursoNome: concursoData['nome'] ?? 'Edital desconhecido',
        banca: concursoData['banca'] ?? '?',
        topicos: topicosPorMateriaId[id] ?? [],
      );
    }).toList();
  }

  /// Agrupa matérias similares e retorna grupos com sugestões de vínculo
  static Future<List<GrupoMateriaSimilar>> obterGruposMateriaSimilar({
    double limiarSimilaridade = 0.70,
  }) async {
    final todasMaterias = await _obterTodasAsMaterias();

    if (todasMaterias.isEmpty) return [];

    final grupos = <String, GrupoMateriaSimilar>{};
    final jaProcesadas = <String>{};

    for (int i = 0; i < todasMaterias.length; i++) {
      if (jaProcesadas.contains(todasMaterias[i].id)) continue;

      final materiaAtual = todasMaterias[i];
      final materiasNoGrupo = [materiaAtual];
      jaProcesadas.add(materiaAtual.id);

      for (int j = i + 1; j < todasMaterias.length; j++) {
        if (jaProcesadas.contains(todasMaterias[j].id)) continue;

        final similaridade = _calcularSimilaridade(
          materiaAtual.nome,
          todasMaterias[j].nome,
        );

        if (similaridade >= limiarSimilaridade) {
          materiasNoGrupo.add(todasMaterias[j]);
          jaProcesadas.add(todasMaterias[j].id);
        }
      }

      if (materiasNoGrupo.length > 1) {
        final chaveGrupo = 'grupo_${materiaAtual.nome.toLowerCase().replaceAll(RegExp(r'\s+'), '_')}';
        grupos[chaveGrupo] = GrupoMateriaSimilar(
          nomePrincipal: materiaAtual.nome,
          materias: materiasNoGrupo,
          nivelSimilaridadeMedia: materiasNoGrupo
              .skip(1)
              .map((m) => _calcularSimilaridade(materiaAtual.nome, m.nome))
              .reduce((a, b) => (a + b) / 2),
        );
      }
    }

    return grupos.values.toList()
      ..sort((a, b) => b.nivelSimilaridadeMedia.compareTo(a.nivelSimilaridadeMedia));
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
    double limiarSimilaridade = 0.65,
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

      final similaridade = _calcularSimilaridade(materia.nome, outraMateria.nome);

      if (similaridade >= limiarSimilaridade) {
        similares.add(
          MateriaSimilarResultado(
            materia: outraMateria,
            nivelSimilaridade: similaridade,
          ),
        );
      }
    }

    similares.sort((a, b) => b.nivelSimilaridade.compareTo(a.nivelSimilaridade));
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

  MateriaDados({
    required this.id,
    required this.nome,
    required this.concursoId,
    required this.concursoNome,
    required this.banca,
    required this.topicos,
  });

  String get displayNome => '$nome - $banca $concursoNome';
}

/// Grupo de matérias similares
class GrupoMateriaSimilar {
  final String nomePrincipal;
  final List<MateriaDados> materias;
  final double nivelSimilaridadeMedia;

  GrupoMateriaSimilar({
    required this.nomePrincipal,
    required this.materias,
    required this.nivelSimilaridadeMedia,
  });

  // Getters seguros dentro do escopo da classe
  String get concursoId => materias.isNotEmpty ? materias.first.concursoId : '';
  String get concursoDestinoId => materias.isNotEmpty ? materias.first.concursoId : '';
  String get concursoDestinoNome => materias.isNotEmpty ? materias.first.concursoNome : '';
  String get percentualSimilaridade => '${(nivelSimilaridadeMedia * 100).toStringAsFixed(0)}%';
}

/// Resultado de busca de matérias similares
class MateriaSimilarResultado {
  final MateriaDados materia;
  final double nivelSimilaridade;

  MateriaSimilarResultado({
    required this.materia,
    required this.nivelSimilaridade,
  });

  String get percentualSimilaridade => '${(nivelSimilaridade * 100).toStringAsFixed(0)}%';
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
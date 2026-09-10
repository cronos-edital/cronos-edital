import 'dart:convert';
import '../db/app_storage.dart';
import '../db/database_helper.dart';
import '../log_utils.dart';

class EditalProcessadoData {
  final List<Map<String, dynamic>> materiasDesteConcurso;
  final int totalSegundosConcurso;
  final int totalResolvidasConcurso;
  final int totalAcertosConcurso;
  final int totalTopicosConcurso;
  final int totalTopicosConcluidosConcurso;
  final int segundosNaoAtribuidos;
  final List<dynamic> todosTopicos;
  final List<dynamic> todosSubtopicos;
  final List<dynamic> todasQuestoes;

  EditalProcessadoData({
    required this.materiasDesteConcurso,
    required this.totalSegundosConcurso,
    required this.totalResolvidasConcurso,
    required this.totalAcertosConcurso,
    required this.totalTopicosConcurso,
    required this.totalTopicosConcluidosConcurso,
    required this.segundosNaoAtribuidos,
    required this.todosTopicos,
    required this.todosSubtopicos,
    required this.todasQuestoes,
  });
}

class EditalController {
  static Future<List<dynamic>> _lerLista(AppStorage prefs, String chave) async {
    final json = prefs.getString(chave);
    if (json == null || json.isEmpty) return [];
    try {
      final decoded = jsonDecode(json);
      return decoded is List ? decoded : [];
    } catch (e) {
      logErroTratado('EditalController._lerLista', e);
      return [];
    }
  }

  static String _idConcursoDaMateria(Map materia) {
    return (materia['concursoId'] ??
            materia['concurso_id'] ??
            materia['id_concurso'] ??
            '')
        .toString();
  }

  static Future<void> atualizarConfiguracoesData({
    required Map<String, dynamic> concurso,
    required bool preEdital,
    required DateTime? dataProva,
  }) async {
    concurso['preEdital'] = preEdital;
    concurso['data_prova'] = preEdital ? null : dataProva?.toIso8601String();

    final prefs = await AppStorage.getInstance();
    final jsonConcursos = prefs.getString('ct_concursos');
    if (jsonConcursos == null || jsonConcursos.isEmpty) return;

    final decoded = jsonDecode(jsonConcursos);
    if (decoded is! List) return;

    for (var i = 0; i < decoded.length; i++) {
      if (decoded[i] is Map &&
          decoded[i]['id'].toString() == concurso['id'].toString()) {
        decoded[i]['preEdital'] = preEdital;
        decoded[i]['data_prova'] = concurso['data_prova'];
      }
    }

    await prefs.setString('ct_concursos', jsonEncode(decoded));
  }

  static Future<EditalProcessadoData> processarEdital(String concursoId) async {
    final prefs = await AppStorage.getInstance();

    final todasMaterias = await DatabaseHelper.instance.getMateriasPorConcurso(
      concursoId,
    );
    final todosTopicos = await _lerLista(prefs, 'ct_topicos');
    final todosSubtopicos = await _lerLista(prefs, 'ct_subtopicos');
    final todasSessoes = await DatabaseHelper.instance.getSessoes();
    final todasQuestoes = await _lerLista(prefs, 'ct_questoes');

    final materiasDoConcurso = todasMaterias
        .whereType<Map>()
        .where((m) => _idConcursoDaMateria(m) == concursoId)
        .map((m) => Map<String, dynamic>.from(m))
        .toList();

    materiasDoConcurso.sort((a, b) {
      final ordemA = int.tryParse(a['ordem']?.toString() ?? '0') ?? 0;
      final ordemB = int.tryParse(b['ordem']?.toString() ?? '0') ?? 0;
      return ordemA.compareTo(ordemB);
    });

    var totalSegundosConcurso = 0;
    var totalResolvidasConcurso = 0;
    var totalAcertosConcurso = 0;
    var totalTopicosConcurso = 0;
    var totalTopicosConcluidosConcurso = 0;

    String normalizar(String s) => s.trim().toLowerCase();

    final sessoesDoConcursoAindaNaoAtribuidas = todasSessoes
        .whereType<Map>()
        .where((s) => (s['concursoId'] ?? '').toString() == concursoId)
        .toList();

    final questoesDoConcursoAindaNaoAtribuidas = todasQuestoes
        .whereType<Map>()
        .where((q) => (q['concursoId'] ?? '').toString() == concursoId)
        .toList();

    for (final materia in materiasDoConcurso) {
      final materiaId = materia['id'].toString();
      final nomeMateria = normalizar(
        (materia['nome'] ?? materia['titulo'] ?? '').toString(),
      );

      final topicosDaMateria = todosTopicos
          .whereType<Map>()
          .where((t) => (t['materiaId'] ?? '').toString() == materiaId)
          .toList();

      bool sessaoDestaMateria(Map s) {
        if ((s['materiaId'] ?? '').toString() == materiaId) return true;
        final nomeSessao = s['materiaNome'];
        return nomeSessao != null &&
            nomeMateria.isNotEmpty &&
            normalizar(nomeSessao.toString()) == nomeMateria;
      }

      bool questaoDestaMateria(Map q) {
        if ((q['materiaId'] ?? '').toString() == materiaId) return true;
        final nomeQuestao = q['materiaNome'];
        return nomeQuestao != null &&
            nomeMateria.isNotEmpty &&
            normalizar(nomeQuestao.toString()) == nomeMateria;
      }

      final sessoesDaMateria = sessoesDoConcursoAindaNaoAtribuidas
          .where(sessaoDestaMateria)
          .toList();

      final segundos = sessoesDaMateria.fold<int>(
        0,
        (acc, s) =>
            acc + (int.tryParse(s['duracaoSegundos']?.toString() ?? '0') ?? 0),
      );
      sessoesDoConcursoAindaNaoAtribuidas.removeWhere(sessaoDestaMateria);

      final questoesDaMateria = questoesDoConcursoAindaNaoAtribuidas
          .where(questaoDestaMateria)
          .toList();

      var resolvidas = 0;
      var acertos = 0;
      for (final q in questoesDaMateria) {
        resolvidas += int.tryParse(q['resolvidas']?.toString() ?? '0') ?? 0;
        acertos += int.tryParse(q['acertos']?.toString() ?? '0') ?? 0;
      }
      questoesDoConcursoAindaNaoAtribuidas.removeWhere(questaoDestaMateria);

      final topicosConcluidos = topicosDaMateria
          .where((t) => t['estudado'] == true)
          .length;

      materia['_segundos'] = segundos;
      materia['_resolvidas'] = resolvidas;
      materia['_acertos'] = acertos;
      materia['_topicosTotal'] = topicosDaMateria.length;
      materia['_topicosConcluidos'] = topicosConcluidos;

      totalSegundosConcurso += segundos;
      totalResolvidasConcurso += resolvidas;
      totalAcertosConcurso += acertos;
      totalTopicosConcurso += topicosDaMateria.length;
      totalTopicosConcluidosConcurso += topicosConcluidos;
    }

    final segundosNaoAtribuidos = sessoesDoConcursoAindaNaoAtribuidas.fold<int>(
      0,
      (acc, s) =>
          acc + (int.tryParse(s['duracaoSegundos']?.toString() ?? '0') ?? 0),
    );
    totalSegundosConcurso += segundosNaoAtribuidos;

    for (final q in questoesDoConcursoAindaNaoAtribuidas) {
      totalResolvidasConcurso +=
          int.tryParse(q['resolvidas']?.toString() ?? '0') ?? 0;
      totalAcertosConcurso +=
          int.tryParse(q['acertos']?.toString() ?? '0') ?? 0;
    }

    return EditalProcessadoData(
      materiasDesteConcurso: materiasDoConcurso,
      totalSegundosConcurso: totalSegundosConcurso,
      totalResolvidasConcurso: totalResolvidasConcurso,
      totalAcertosConcurso: totalAcertosConcurso,
      totalTopicosConcurso: totalTopicosConcurso,
      totalTopicosConcluidosConcurso: totalTopicosConcluidosConcurso,
      segundosNaoAtribuidos: segundosNaoAtribuidos,
      todosTopicos: todosTopicos,
      todosSubtopicos: todosSubtopicos,
      todasQuestoes: todasQuestoes,
    );
  }
}

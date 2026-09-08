import 'dart:convert';
import '../db/app_storage.dart';
import '../log_utils.dart';

/// Serviço para vincular/reutilizar uma matéria comum entre editais.
///
/// Modelo adotado: COPIA RASTREADA — igual ao que o desktop já faz para
/// flashcards vinculados (`_copyFlashcardsBetweenTargets`). Ao "vincular"
/// uma matéria de outro concurso, o app CLONA a matéria + tópicos +
/// subtópicos para o concurso atual, com progresso ('estudado') zerado e
/// independente do original. A cópia guarda `origemMateriaId` apontando
/// para a matéria de origem — isso serve só para:
///   1) Evitar vincular a mesma matéria duas vezes no mesmo concurso.
///   2) Permitir no futuro identificar quais matérias são cópias vinculadas.
///
/// Não é um compartilhamento em tempo real: estudar um tópico na cópia não
/// afeta o progresso da matéria original, e vice-versa — mesma limitação
/// que já existe no desktop para flashcards.
class VinculoMateriasService {
  /// Uma matéria "candidata" a ser vinculada: dados da matéria + do
  /// concurso de origem, para exibir numa lista de seleção.
  static Future<List<Map<String, dynamic>>> listarMateriasDisponiveis(String concursoAtualId) async {
    final prefs = await AppStorage.getInstance();

    final todasMaterias = _decodificarLista(prefs.getString('ct_materias'));
    final todosConcursos = _decodificarLista(prefs.getString('ct_concursos'));

    final concursoPorId = {for (final c in todosConcursos) c['id'].toString(): c};

    String idConcursoDaMateria(Map m) => (m['concursoId'] ?? m['concurso_id'] ?? m['id_concurso'] ?? '').toString();

    final candidatas = todasMaterias.where((m) => idConcursoDaMateria(m) != concursoAtualId).map((m) {
      final concursoOrigemId = idConcursoDaMateria(m);
      final concurso = concursoPorId[concursoOrigemId];
      return {
        'materia': m,
        'concursoNome': concurso != null ? (concurso['nome'] ?? concurso['titulo'] ?? 'Edital') : 'Edital',
        'concursoId': concursoOrigemId,
      };
    }).toList();

    // Ordena por nome do concurso, depois nome da matéria — facilita achar na lista.
    candidatas.sort((a, b) {
      final c = (a['concursoNome'] as String).compareTo(b['concursoNome'] as String);
      if (c != 0) return c;
      final nomeA = ((a['materia'] as Map)['nome'] ?? '').toString();
      final nomeB = ((b['materia'] as Map)['nome'] ?? '').toString();
      return nomeA.compareTo(nomeB);
    });

    return candidatas;
  }

  /// IDs de matérias de origem já vinculadas neste concurso — usado para
  /// não deixar vincular a mesma matéria duas vezes.
  static Future<Set<String>> origensJaVinculadas(String concursoId) async {
    final prefs = await AppStorage.getInstance();
    final todasMaterias = _decodificarLista(prefs.getString('ct_materias'));
    String idConcursoDaMateria(Map m) => (m['concursoId'] ?? m['concurso_id'] ?? m['id_concurso'] ?? '').toString();
    return todasMaterias
        .where((m) => idConcursoDaMateria(m) == concursoId && m['origemMateriaId'] != null)
        .map((m) => m['origemMateriaId'].toString())
        .toSet();
  }

  /// Clona a matéria [materiaOrigemId] (com seus tópicos e subtópicos)
  /// para dentro do concurso [concursoDestinoId]. Retorna a nova matéria
  /// criada, ou null se a matéria de origem não existir ou já estiver
  /// vinculada nesse concurso.
  static Future<Map<String, dynamic>?> vincularMateria({
    required String materiaOrigemId,
    required String concursoDestinoId,
  }) async {
    final prefs = await AppStorage.getInstance();
    final agora = DateTime.now();

    final materias = _decodificarLista(prefs.getString('ct_materias'));
    final topicos = _decodificarLista(prefs.getString('ct_topicos'));
    final subtopicos = _decodificarLista(prefs.getString('ct_subtopicos'));

    final materiaOrigem = materias.firstWhere(
      (m) => m['id'].toString() == materiaOrigemId,
      orElse: () => <String, dynamic>{},
    );
    if (materiaOrigem.isEmpty) return null;

    final jaVinculadas = await origensJaVinculadas(concursoDestinoId);
    if (jaVinculadas.contains(materiaOrigemId)) return null;

    final novaMateriaId = 'materia_${agora.microsecondsSinceEpoch}_vinc';
    final novaMateria = <String, dynamic>{
      'id': novaMateriaId,
      'concursoId': concursoDestinoId,
      'nome': materiaOrigem['nome'] ?? 'Matéria',
      'origemMateriaId': materiaOrigemId,
      'vinculadaEm': agora.toIso8601String(),
    };
    materias.add(novaMateria);

    final topicosOrigem = topicos.where((t) => (t['materiaId'] ?? '').toString() == materiaOrigemId).toList();
    final novosTopicosPorOrigemId = <String, String>{}; // topicoOrigemId -> novoTopicoId

    for (final t in topicosOrigem) {
      final topicoOrigemId = t['id'].toString();
      final novoTopicoId = 'topico_${agora.microsecondsSinceEpoch}_${novosTopicosPorOrigemId.length}_vinc';
      novosTopicosPorOrigemId[topicoOrigemId] = novoTopicoId;
      topicos.add({
        'id': novoTopicoId,
        'materiaId': novaMateriaId,
        'nome': t['nome'] ?? t['titulo'] ?? 'Tópico',
        'estudado': false,
      });
    }

    final novosSubtopicos = <Map<String, dynamic>>[];
    for (final s in subtopicos) {
      final topicoOrigemId = (s['topicoId'] ?? '').toString();
      final novoTopicoId = novosTopicosPorOrigemId[topicoOrigemId];
      if (novoTopicoId == null) continue; // subtópico de um tópico fora desta matéria
      novosSubtopicos.add({
        'id': 'subtopico_${agora.microsecondsSinceEpoch}_${novosSubtopicos.length}_vinc',
        'topicoId': novoTopicoId,
        'nome': s['nome'] ?? s['titulo'] ?? 'Subtópico',
        'estudado': false,
      });
    }
    subtopicos.addAll(novosSubtopicos);

    await prefs.setString('ct_materias', jsonEncode(materias));
    await prefs.setString('ct_topicos', jsonEncode(topicos));
    if (novosSubtopicos.isNotEmpty) {
      await prefs.setString('ct_subtopicos', jsonEncode(subtopicos));
    }

    return novaMateria;
  }

  static List<Map<String, dynamic>> _decodificarLista(String? json) {
    if (json == null || json.isEmpty) return [];
    try {
      final d = jsonDecode(json);
      if (d is List) return d.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (e) {
      // Coleção salva em formato antigo/corrompido: trata como vazia — a
      // lista de matérias vinculáveis simplesmente fica sem essa fonte.
      logErroTratado('VinculoMateriasService._decodificarLista', e);
    }
    return [];
  }
}
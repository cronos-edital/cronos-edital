import 'dart:convert';

import '../db/app_storage.dart';
import 'vinculo_materias_service.dart';

/// Leitura e marcação dos subtópicos de um tópico (`ct_subtopicos`).
///
/// Usado pela tela da matéria e pelo cronômetro, para os dois enxergarem o
/// mesmo status "estudado".
class SubtopicosService {
  const SubtopicosService._();

  static const _colecao = 'ct_subtopicos';

  /// Ausente (`null`) conta como pendente.
  static bool estaEstudado(Map<String, dynamic> subtopico) =>
      subtopico['estudado'] == true;

  /// Subtópicos do tópico, os pendentes primeiro; dentro de cada grupo
  /// mantém a ordem do edital.
  static Future<List<Map<String, dynamic>>> doTopico(String topicoId) async {
    if (topicoId.isEmpty) return const [];
    final todos = await _ler();
    final doTopico = todos
        .where(
          (s) => (s['topicoId'] ?? s['topico_id'] ?? '').toString() == topicoId,
        )
        .toList();
    return [
      ...doTopico.where((s) => !estaEstudado(s)),
      ...doTopico.where(estaEstudado),
    ];
  }

  /// `(estudados, total)` de uma lista de subtópicos.
  static (int, int) resumo(List<Map<String, dynamic>> subtopicos) =>
      (subtopicos.where(estaEstudado).length, subtopicos.length);

  /// Grava o status e propaga para as matérias vinculadas ("Unir").
  /// `false` quando o subtópico não existe (nada é alterado).
  static Future<bool> definirEstudado(String subtopicoId, bool estudado) async {
    final storage = await AppStorage.getInstance();
    final todos = await _ler();
    var mudou = false;
    for (final s in todos) {
      if (s['id'].toString() == subtopicoId) {
        s['estudado'] = estudado;
        mudou = true;
        break;
      }
    }
    if (!mudou) return false;
    await storage.setString(_colecao, jsonEncode(todos));
    await VinculoMateriasService.propagarSubtopicoEstudado(
      subtopicoId,
      estudado,
    );
    return true;
  }

  static Future<List<Map<String, dynamic>>> _ler() async {
    final storage = await AppStorage.getInstance();
    final bruto = storage.getString(_colecao);
    if (bruto == null || bruto.isEmpty) return [];
    try {
      final decodificado = jsonDecode(bruto);
      if (decodificado is! List) return [];
      return decodificado
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return [];
    }
  }
}

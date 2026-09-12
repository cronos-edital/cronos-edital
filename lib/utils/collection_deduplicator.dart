class DeduplicationResult {
  const DeduplicationResult({
    required this.records,
    required this.removed,
    required this.usedNameFallback,
  });

  final List<dynamic> records;
  final List<dynamic> removed;
  final bool usedNameFallback;

  bool get changed => removed.isNotEmpty;
}

/// Deduplicação conservadora para coleções serializadas do domínio.
///
/// Regra principal: um ID estável identifica a entidade. Nome normalizado só
/// pode ser usado como fallback quando o registro não possui ID e apenas nas
/// coleções em que existe relação pai conhecida (tópico -> matéria e
/// subtópico -> tópico).
class CollectionDeduplicator {
  const CollectionDeduplicator._();

  static DeduplicationResult deduplicate(
    String collection,
    List<dynamic> input,
  ) {
    final output = <dynamic>[];
    final indexesBySignature = <String, int>{};
    final removed = <dynamic>[];
    var usedNameFallback = false;

    for (final item in input) {
      if (item is! Map) {
        output.add(item);
        continue;
      }

      final map = Map<String, dynamic>.from(item);
      final id = map['id']?.toString().trim() ?? '';

      String? signature;
      if (id.isNotEmpty) {
        signature = 'id:$id';
      } else {
        final fallback = _fallbackSignature(collection, map);
        if (fallback != null) {
          signature = fallback;
          usedNameFallback = true;
        }
      }

      if (signature == null) {
        output.add(item);
        continue;
      }

      final existingIndex = indexesBySignature[signature];
      if (existingIndex == null) {
        indexesBySignature[signature] = output.length;
        output.add(item);
        continue;
      }

      // Mantém o conteúdo mais recente para a MESMA identidade, preservando
      // a posição original da entidade na coleção.
      removed.add(output[existingIndex]);
      output[existingIndex] = item;
    }

    return DeduplicationResult(
      records: output,
      removed: removed,
      usedNameFallback: usedNameFallback,
    );
  }

  static String? _fallbackSignature(
    String collection,
    Map<String, dynamic> item,
  ) {
    final nome = (item['nome'] ?? item['titulo'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    if (nome.isEmpty) return null;

    if (collection == 'ct_topicos') {
      final materiaId = item['materiaId']?.toString().trim() ?? '';
      if (materiaId.isEmpty) return null;
      return 'fallback:topico:$materiaId:$nome';
    }

    if (collection == 'ct_subtopicos') {
      final topicoId = item['topicoId']?.toString().trim() ?? '';
      if (topicoId.isEmpty) return null;
      return 'fallback:subtopico:$topicoId:$nome';
    }

    return null;
  }

  static String describeRecord(dynamic item) {
    if (item is Map) {
      final id = item['id']?.toString().trim() ?? '';
      if (id.isNotEmpty) return id;

      final nome = (item['nome'] ?? item['titulo'] ?? '').toString().trim();
      if (nome.isNotEmpty) return 'sem-id:$nome';
    }
    return 'registro-sem-identificador';
  }
}

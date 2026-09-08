import 'dart:convert';
import '../db/app_storage.dart';
import '../log_utils.dart';

/// Serviço de limpeza única (migração) para remover concursos duplicados
/// que ficaram no dispositivo por causa de um bug antigo na importação de
/// editais premium (cada reinstalação criava um concurso novo em vez de
/// atualizar o existente).
///
/// Roda no máximo uma vez por dispositivo: guarda uma flag em
/// SharedPreferences (`_kFlagLimpezaFeita`) e não faz nada nas próximas
/// vezes que for chamado. Chame [executar] uma vez no início do app
/// (ex: no main.dart, antes de runApp, ou no initState da tela inicial).
class LimpezaDuplicadosService {
  static const String _kFlagLimpezaFeita = 'ct_limpeza_duplicados_v1_feita';

  /// Executa a limpeza de concursos duplicados, se ainda não tiver rodado
  /// neste dispositivo. Agrupa concursos por (nome + banca) normalizados e,
  /// para cada grupo com mais de um concurso, mantém apenas o mais recente
  /// (`criadoEm` mais novo, ou o último da lista se não houver essa data) e
  /// remove os demais — junto com as matérias/tópicos/subtópicos órfãos e
  /// os registros correspondentes no SQLite.
  ///
  /// Retorna quantos concursos duplicados foram removidos (0 se a limpeza
  /// já tinha rodado antes, ou se não havia duplicados).
  static Future<int> executar({Future<void> Function(String concursoId, List<String> materiaIds)? removerDoSqlite}) async {
    final prefs = await AppStorage.getInstance();

    final jaExecutou = prefs.getBool(_kFlagLimpezaFeita) ?? false;
    if (jaExecutou) return 0;

    try {
      return await _executarLimpeza(prefs, removerDoSqlite);
    } finally {
      // Marca como feito mesmo se não houver nada para limpar, ou se der
      // erro no meio — não queremos tentar de novo a cada abertura do app.
      await prefs.setBool(_kFlagLimpezaFeita, true);
    }
  }

  static Future<int> _executarLimpeza(
    AppStorage prefs,
    Future<void> Function(String concursoId, List<String> materiaIds)? removerDoSqlite,
  ) async {
    List<dynamic> ler(String chave) {
      final json = prefs.getString(chave);
      if (json == null || json.isEmpty) return [];
      try {
        final d = jsonDecode(json);
        return d is List ? d : [];
      } catch (e) {
        // Coleção salva em formato antigo/corrompido: trata como vazia —
        // essa migração é best-effort, não pode travar o app na abertura.
        logErroTratado('LimpezaDuplicadosService._executarLimpeza.ler', e);
        return [];
      }
    }

    final concursos = ler('ct_concursos').whereType<Map>().map((c) => Map<String, dynamic>.from(c)).toList();
    if (concursos.length < 2) return 0;

    // Agrupa por chave normalizada (nome + banca + cargo, minúsculo e sem espaços extras)
    String chaveDe(Map<String, dynamic> c) {
      final nome = (c['nome'] ?? '').toString().trim().toLowerCase();
      final banca = (c['banca'] ?? '').toString().trim().toLowerCase();
      final cargo = (c['cargo'] ?? '').toString().trim().toLowerCase();
      return '$nome|$banca|$cargo';
    }

    final grupos = <String, List<Map<String, dynamic>>>{};
    for (final c in concursos) {
      grupos.putIfAbsent(chaveDe(c), () => []).add(c);
    }

    final idsParaRemover = <String>{};

    for (final grupo in grupos.values) {
      if (grupo.length < 2) continue;

      // Ordena para escolher qual manter: prioriza 'criadoEm' mais recente;
      // se não houver essa data em algum, cai para a ordem original (assume
      // que o último da lista é o mais recente, já que são adicionados no fim).
      grupo.sort((a, b) {
        final dataA = DateTime.tryParse((a['criadoEm'] ?? '').toString());
        final dataB = DateTime.tryParse((b['criadoEm'] ?? '').toString());
        if (dataA != null && dataB != null) return dataA.compareTo(dataB);
        return 0;
      });

      // Mantém o último (mais recente); marca os demais para remoção.
      final manter = grupo.last;
      for (final c in grupo) {
        if (c['id'] != manter['id']) {
          idsParaRemover.add(c['id'].toString());
        }
      }
    }

    if (idsParaRemover.isEmpty) return 0;

    // Calcula, por concurso removido, quais materiaIds pertenciam a ele —
    // usado tanto para limpar SharedPreferences quanto para repassar ao
    // SQLite (que exige a lista explícita de materiaIds na remoção).
    final materiasPreExclusao = ler('ct_materias').whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
    final materiaIdsPorConcurso = <String, List<String>>{
      for (final id in idsParaRemover)
        id: materiasPreExclusao.where((m) => m['concursoId'].toString() == id).map((m) => m['id'].toString()).toList(),
    };

    // Remove os concursos duplicados
    final concursosLimpos = concursos.where((c) => !idsParaRemover.contains(c['id'].toString())).toList();
    await prefs.setString('ct_concursos', jsonEncode(concursosLimpos));

    // Registra os IDs removidos como "excluídos" (tombstone/lápide). Isso é
    // essencial: a sincronização com o desktop mescla listas por união de ID
    // (nunca remove nada por conta própria), então sem essa lápide o
    // concurso duplicado que já foi sincronizado para o desktop antes desta
    // limpeza voltaria a aparecer no celular na próxima sincronização — e
    // continuaria duplicado no desktop também, já que o desktop nunca fica
    // sabendo que esse ID deveria sumir.
    final excluidosAtuais = ler('ct_excluidos_concursos').whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    final idsJaExcluidos = excluidosAtuais.map((e) => e['id'].toString()).toSet();
    for (final id in idsParaRemover) {
      if (!idsJaExcluidos.contains(id)) {
        excluidosAtuais.add({'id': id, 'excluidoEm': DateTime.now().toIso8601String()});
      }
    }
    await prefs.setString('ct_excluidos_concursos', jsonEncode(excluidosAtuais));

    // Remove matérias órfãs (vinculadas aos concursos removidos)
    final materiaIdsRemovidas = materiaIdsPorConcurso.values.expand((ids) => ids).toSet();
    final materiasLimpas = materiasPreExclusao.where((m) => !materiaIdsRemovidas.contains(m['id'].toString())).toList();
    await prefs.setString('ct_materias', jsonEncode(materiasLimpas));

    // Remove tópicos órfãos (vinculados às matérias removidas)
    final topicos = ler('ct_topicos').whereType<Map>().map((t) => Map<String, dynamic>.from(t)).toList();
    final topicoIdsRemovidos = topicos.where((t) => materiaIdsRemovidas.contains(t['materiaId'].toString())).map((t) => t['id'].toString()).toSet();
    final topicosLimpos = topicos.where((t) => !topicoIdsRemovidos.contains(t['id'].toString())).toList();
    await prefs.setString('ct_topicos', jsonEncode(topicosLimpos));

    // Remove subtópicos órfãos (vinculados aos tópicos removidos)
    final subtopicos = ler('ct_subtopicos').whereType<Map>().map((s) => Map<String, dynamic>.from(s)).toList();
    final subtopicosLimpos = subtopicos.where((s) => !topicoIdsRemovidos.contains(s['topicoId'].toString())).toList();
    await prefs.setString('ct_subtopicos', jsonEncode(subtopicosLimpos));

    // Remove do SQLite, se um callback de remoção foi fornecido
    if (removerDoSqlite != null) {
      for (final id in idsParaRemover) {
        try {
          await removerDoSqlite(id, materiaIdsPorConcurso[id] ?? const []);
        } catch (e) {
          // Ignora falha individual de remoção no SQLite — o dado principal
          // (SharedPreferences) já foi limpo, que é o que a UI usa. Loga
          // para dar pra investigar inconsistência entre SQLite e prefs depois.
          logErroTratado('LimpezaDuplicadosService._executarLimpeza.removerDoSqlite', e);
        }
      }
    }

    return idsParaRemover.length;
  }
}
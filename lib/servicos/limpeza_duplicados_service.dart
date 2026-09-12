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
  /// neste dispositivo.
  ///
  /// A identidade estável (ID) continua soberana. A comparação por
  /// nome+banca+cargo existe somente como fallback explícito da migração
  /// legada de editais `origem=premium`, cujo bug histórico podia gerar IDs
  /// diferentes para o mesmo item do catálogo.
  ///
  /// Antes de qualquer remoção são criados snapshots das coleções afetadas.
  /// Se houver JSON corrompido ou se o backup falhar, a operação aborta sem
  /// marcar a migração como concluída e poderá ser tentada novamente.
  static Future<int> executar({
    Future<void> Function(String concursoId, List<String> materiaIds)?
    removerDoSqlite,
  }) async {
    final prefs = await AppStorage.getInstance();

    final jaExecutou = prefs.getBool(_kFlagLimpezaFeita) ?? false;
    if (jaExecutou) return 0;

    try {
      final removidos = await _executarLimpeza(prefs, removerDoSqlite);
      await prefs.setBool(_kFlagLimpezaFeita, true);
      return removidos;
    } catch (error, stackTrace) {
      // Não marca a flag: se a causa for um cache corrompido, o backup fica
      // disponível para diagnóstico e a limpeza pode ser repetida depois da
      // recuperação, sem ter apagado dados no meio do caminho.
      logErroTratado('LimpezaDuplicadosService.executar', error, stackTrace);
      return 0;
    }
  }

  static Future<int> _executarLimpeza(
    AppStorage prefs,
    Future<void> Function(String concursoId, List<String> materiaIds)?
    removerDoSqlite,
  ) async {
    final concursos = (await prefs.lerListaJsonProtegida(
      'ct_concursos',
      origem: 'LimpezaDuplicadosService',
    )).whereType<Map>().map((c) => Map<String, dynamic>.from(c)).toList();
    if (concursos.length < 2) return 0;

    // Fallback de nome SOMENTE para registros premium legados. Concursos
    // manuais com o mesmo nome/banca/cargo são entidades legítimas distintas
    // e jamais entram neste agrupamento.
    String? chaveFallbackPremium(Map<String, dynamic> c) {
      if ((c['origem'] ?? '').toString() != 'premium') return null;

      final nome = (c['nome'] ?? '').toString().trim().toLowerCase();
      final banca = (c['banca'] ?? '').toString().trim().toLowerCase();
      final cargo = (c['cargo'] ?? '').toString().trim().toLowerCase();
      if (nome.isEmpty) return null;
      return 'premium:$nome|$banca|$cargo';
    }

    final gruposFallback = <String, List<Map<String, dynamic>>>{};
    for (final concurso in concursos) {
      final chave = chaveFallbackPremium(concurso);
      if (chave == null) continue;
      gruposFallback.putIfAbsent(chave, () => []).add(concurso);
    }

    final idsParaRemover = <String>{};

    for (final grupo in gruposFallback.values) {
      if (grupo.length < 2) continue;

      // Ordena para escolher qual manter: prioriza 'criadoEm' mais recente;
      // se as datas não existirem/forem inválidas, mantém a ordem recebida e
      // usa o último registro como candidato mais novo.
      grupo.sort((a, b) {
        final dataA = DateTime.tryParse((a['criadoEm'] ?? '').toString());
        final dataB = DateTime.tryParse((b['criadoEm'] ?? '').toString());
        if (dataA != null && dataB != null) return dataA.compareTo(dataB);
        return 0;
      });

      final manter = grupo.last;
      final idManter = manter['id']?.toString().trim() ?? '';
      for (final concurso in grupo) {
        final id = concurso['id']?.toString().trim() ?? '';
        if (id.isEmpty || id == idManter) continue;
        idsParaRemover.add(id);
      }
    }

    if (idsParaRemover.isEmpty) return 0;

    // Lê TUDO antes da primeira escrita. Qualquer corrupção lança exceção,
    // gera backup pela camada AppStorage e aborta a limpeza inteira.
    final materiasPreExclusao = (await prefs.lerListaJsonProtegida(
      'ct_materias',
      origem: 'LimpezaDuplicadosService',
    )).whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
    final topicos = (await prefs.lerListaJsonProtegida(
      'ct_topicos',
      origem: 'LimpezaDuplicadosService',
    )).whereType<Map>().map((t) => Map<String, dynamic>.from(t)).toList();
    final subtopicos = (await prefs.lerListaJsonProtegida(
      'ct_subtopicos',
      origem: 'LimpezaDuplicadosService',
    )).whereType<Map>().map((s) => Map<String, dynamic>.from(s)).toList();
    final excluidosAtuais = (await prefs.lerListaJsonProtegida(
      'ct_excluidos_concursos',
      origem: 'LimpezaDuplicadosService',
    )).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

    final materiaIdsPorConcurso = <String, List<String>>{
      for (final id in idsParaRemover)
        id: materiasPreExclusao
            .where((m) => m['concursoId'].toString() == id)
            .map((m) => m['id'].toString())
            .toList(),
    };
    final materiaIdsRemovidas = materiaIdsPorConcurso.values
        .expand((ids) => ids)
        .toSet();
    final topicoIdsRemovidos = topicos
        .where((t) => materiaIdsRemovidas.contains(t['materiaId'].toString()))
        .map((t) => t['id'].toString())
        .toSet();

    // Snapshot obrigatório antes da primeira mutação. Se qualquer gravação de
    // backup falhar, preserve() lança e nada abaixo é executado.
    await prefs.criarBackupColecao(
      'ct_concursos',
      reason: 'antes_limpeza_duplicados',
      affectedRecordIds: idsParaRemover,
    );
    await prefs.criarBackupColecao(
      'ct_materias',
      reason: 'antes_limpeza_duplicados',
      affectedRecordIds: materiaIdsRemovidas,
    );
    await prefs.criarBackupColecao(
      'ct_topicos',
      reason: 'antes_limpeza_duplicados',
      affectedRecordIds: topicoIdsRemovidos,
    );
    await prefs.criarBackupColecao(
      'ct_subtopicos',
      reason: 'antes_limpeza_duplicados',
      affectedRecordIds: topicoIdsRemovidos,
    );
    await prefs.criarBackupColecao(
      'ct_excluidos_concursos',
      reason: 'antes_limpeza_duplicados',
      affectedRecordIds: idsParaRemover,
    );

    final concursosLimpos = concursos
        .where((c) => !idsParaRemover.contains(c['id'].toString()))
        .toList();
    await prefs.setString('ct_concursos', jsonEncode(concursosLimpos));

    // Tombstones impedem que IDs removidos reapareçam em sincronizações.
    final idsJaExcluidos = excluidosAtuais
        .map((e) => e['id'].toString())
        .toSet();
    for (final id in idsParaRemover) {
      if (!idsJaExcluidos.contains(id)) {
        excluidosAtuais.add({
          'id': id,
          'excluidoEm': DateTime.now().toIso8601String(),
        });
      }
    }
    await prefs.setString(
      'ct_excluidos_concursos',
      jsonEncode(excluidosAtuais),
    );

    final materiasLimpas = materiasPreExclusao
        .where((m) => !materiaIdsRemovidas.contains(m['id'].toString()))
        .toList();
    await prefs.setString('ct_materias', jsonEncode(materiasLimpas));

    final topicosLimpos = topicos
        .where((t) => !topicoIdsRemovidos.contains(t['id'].toString()))
        .toList();
    await prefs.setString('ct_topicos', jsonEncode(topicosLimpos));

    final subtopicosLimpos = subtopicos
        .where((s) => !topicoIdsRemovidos.contains(s['topicoId'].toString()))
        .toList();
    await prefs.setString('ct_subtopicos', jsonEncode(subtopicosLimpos));

    if (removerDoSqlite != null) {
      for (final id in idsParaRemover) {
        try {
          await removerDoSqlite(id, materiaIdsPorConcurso[id] ?? const []);
        } catch (error, stackTrace) {
          // O snapshot permite recuperação, mas a falha do SQLite precisa ser
          // visível no diagnóstico porque pode deixar fontes inconsistentes.
          logErroTratado(
            'LimpezaDuplicadosService._executarLimpeza.removerDoSqlite',
            error,
            stackTrace,
          );
          rethrow;
        }
      }
    }

    return idsParaRemover.length;
  }
}

import 'dart:convert';

import '../db/app_storage.dart';
import '../log_utils.dart';
import 'similaridade_materias.dart';

/// Vínculo entre matérias equivalentes de editais diferentes.
///
/// Modelo: matérias que são o MESMO conteúdo recebem o mesmo `vinculoId`
/// (coluna persistida em `materias`). Nada é duplicado ao vincular:
///  * o tempo de estudo é somado entre todas as matérias do vínculo
///    (veja [idsEquivalentes] e `EditalController.processarEdital`);
///  * o progresso (`estudado`) de tópicos/subtópicos equivalentes — mesmo
///    nome canônico — é propagado entre as matérias do vínculo.
class VinculoMateriasService {
  static const _chaveRejeitados = 'vinculo_materias_rejeitados';

  static String chavePar(String a, String b) =>
      SimilaridadeMaterias.chavePar(a, b);

  // ───────────────────────── leitura/escrita ─────────────────────────

  static List<Map<String, dynamic>> _ler(AppStorage prefs, String chave) =>
      _decodificarLista(prefs.getString(chave));

  static String _concursoDa(Map m) =>
      (m['concursoId'] ?? m['concurso_id'] ?? m['id_concurso'] ?? '')
          .toString();

  static String? _vinculoDe(Map m) {
    final v = m['vinculoId']?.toString().trim();
    return v == null || v.isEmpty ? null : v;
  }

  static String _chaveNome(Map m) {
    final nome = (m['nome'] ?? m['titulo'] ?? '').toString();
    final k = SimilaridadeMaterias.chaveCanonica(nome);
    return k.isEmpty ? nome.trim().toLowerCase() : k;
  }

  // ───────────────────────── consultas ─────────────────────────

  /// IDs de todas as matérias do mesmo vínculo de [materiaId] (inclui ela mesma).
  static Future<List<String>> idsEquivalentes(String materiaId) async {
    final prefs = await AppStorage.getInstance();
    final materias = _ler(prefs, 'ct_materias');
    final alvo = materias
        .where((m) => m['id'].toString() == materiaId)
        .firstOrNull;
    final vinculo = alvo == null ? null : _vinculoDe(alvo);
    if (vinculo == null) return [materiaId];
    return materias
        .where((m) => _vinculoDe(m) == vinculo)
        .map((m) => m['id'].toString())
        .toList();
  }

  /// Candidatas a vincular: matérias de outros editais.
  static Future<List<Map<String, dynamic>>> listarMateriasDisponiveis(
    String concursoAtualId,
  ) async {
    final prefs = await AppStorage.getInstance();
    final todasMaterias = _ler(prefs, 'ct_materias');
    final todosConcursos = _ler(prefs, 'ct_concursos');
    final concursoPorId = {
      for (final c in todosConcursos) c['id'].toString(): c,
    };

    final candidatas = todasMaterias
        .where((m) => _concursoDa(m) != concursoAtualId)
        .map((m) {
          final concursoOrigemId = _concursoDa(m);
          final concurso = concursoPorId[concursoOrigemId];
          return {
            'materia': m,
            'concursoNome': concurso != null
                ? (concurso['nome'] ?? concurso['titulo'] ?? 'Edital')
                : 'Edital',
            'concursoId': concursoOrigemId,
          };
        })
        .toList();

    candidatas.sort((a, b) {
      final c = (a['concursoNome'] as String).compareTo(
        b['concursoNome'] as String,
      );
      if (c != 0) return c;
      final nomeA = ((a['materia'] as Map)['nome'] ?? '').toString();
      final nomeB = ((b['materia'] as Map)['nome'] ?? '').toString();
      return nomeA.compareTo(nomeB);
    });
    return candidatas;
  }

  /// IDs de matérias de outros editais que já estão no mesmo vínculo de
  /// alguma matéria de [concursoId] — não faz sentido oferecê-las de novo.
  static Future<Set<String>> origensJaVinculadas(String concursoId) async {
    final prefs = await AppStorage.getInstance();
    final materias = _ler(prefs, 'ct_materias');
    final vinculosDoConcurso = {
      for (final m in materias)
        if (_concursoDa(m) == concursoId && _vinculoDe(m) != null)
          _vinculoDe(m)!,
    };
    return {
      for (final m in materias)
        if (_concursoDa(m) != concursoId &&
            vinculosDoConcurso.contains(_vinculoDe(m)))
          m['id'].toString(),
    };
  }

  // ───────────────────────── vincular ─────────────────────────

  /// Une [materiaIds] num mesmo vínculo, SEM criar matérias novas.
  ///
  /// Retorna o `vinculoId` resultante, ou null se a união for inválida
  /// (menos de duas matérias existentes, ou duas matérias do mesmo edital
  /// no resultado). Vínculos já existentes dos membros são fundidos.
  static Future<String?> unirMaterias(List<String> materiaIds) async {
    final prefs = await AppStorage.getInstance();
    final materias = _ler(prefs, 'ct_materias');
    final ids = materiaIds.toSet();
    final membros = materias
        .where((m) => ids.contains(m['id'].toString()))
        .toList();
    if (membros.length < 2) return null;

    final vinculosEnvolvidos = {
      for (final m in membros)
        if (_vinculoDe(m) != null) _vinculoDe(m)!,
    };
    final todosOsMembros = materias
        .where(
          (m) =>
              ids.contains(m['id'].toString()) ||
              vinculosEnvolvidos.contains(_vinculoDe(m)),
        )
        .toList();

    final concursos = todosOsMembros.map(_concursoDa).toList();
    if (concursos.toSet().length != concursos.length) return null;

    final vinculoId = vinculosEnvolvidos.isNotEmpty
        ? (vinculosEnvolvidos.toList()..sort()).first
        : 'vinculo_${DateTime.now().microsecondsSinceEpoch}';
    final idsFinais = todosOsMembros.map((m) => m['id'].toString()).toSet();
    for (final m in materias) {
      if (idsFinais.contains(m['id'].toString())) {
        m['vinculoId'] = vinculoId;
      }
    }
    await prefs.setString('ct_materias', jsonEncode(materias));
    await _mesclarProgresso(prefs, idsFinais);
    return vinculoId;
  }

  /// Tira [materiaId] do vínculo. Se sobrar só uma matéria, o vínculo some.
  static Future<void> desfazerVinculo(String materiaId) async {
    final prefs = await AppStorage.getInstance();
    final materias = _ler(prefs, 'ct_materias');
    final alvo = materias
        .where((m) => m['id'].toString() == materiaId)
        .firstOrNull;
    final vinculo = alvo == null ? null : _vinculoDe(alvo);
    if (alvo == null || vinculo == null) return;
    alvo['vinculoId'] = null;
    final restantes = materias.where((m) => _vinculoDe(m) == vinculo).toList();
    if (restantes.length == 1) restantes.first['vinculoId'] = null;
    await prefs.setString('ct_materias', jsonEncode(materias));
  }

  // ───────────────────────── sugestões rejeitadas ─────────────────────────

  static Future<Set<String>> paresRejeitados() async {
    final prefs = await AppStorage.getInstance();
    final bruto = prefs.getString(_chaveRejeitados);
    if (bruto == null || bruto.isEmpty) return {};
    try {
      final d = jsonDecode(bruto);
      if (d is List) return d.map((e) => e.toString()).toSet();
    } catch (e) {
      logErroTratado('VinculoMateriasService.paresRejeitados', e);
    }
    return {};
  }

  /// Registra que o usuário disse "não é a mesma matéria" para o par.
  static Future<void> rejeitarPar(String idA, String idB) =>
      rejeitarGrupo([idA, idB]);

  /// Rejeita todos os pares do grupo (botão "não é a mesma matéria").
  static Future<void> rejeitarGrupo(List<String> materiaIds) async {
    final prefs = await AppStorage.getInstance();
    final atuais = await paresRejeitados();
    for (var i = 0; i < materiaIds.length; i++) {
      for (var j = i + 1; j < materiaIds.length; j++) {
        atuais.add(chavePar(materiaIds[i], materiaIds[j]));
      }
    }
    await prefs.setString(
      _chaveRejeitados,
      jsonEncode(atuais.toList()..sort()),
    );
  }

  // ───────────────────────── progresso compartilhado ─────────────────────────

  /// Une o progresso (OR) de tópicos/subtópicos equivalentes entre [materiaIds].
  static Future<void> _mesclarProgresso(
    AppStorage prefs,
    Set<String> materiaIds,
  ) async {
    final topicos = _ler(prefs, 'ct_topicos');
    final subtopicos = _ler(prefs, 'ct_subtopicos');

    final topicosDoGrupo = topicos
        .where((t) => materiaIds.contains((t['materiaId'] ?? '').toString()))
        .toList();
    final estudadoPorChave = <String, bool>{};
    for (final t in topicosDoGrupo) {
      final k = _chaveNome(t);
      estudadoPorChave[k] =
          (estudadoPorChave[k] ?? false) || t['estudado'] == true;
    }
    var mudouTopicos = false;
    for (final t in topicosDoGrupo) {
      final alvo = estudadoPorChave[_chaveNome(t)] ?? false;
      if (alvo && t['estudado'] != true) {
        t['estudado'] = true;
        mudouTopicos = true;
      }
    }

    // Subtópicos: chave = (chave do tópico, chave do subtópico).
    final chaveTopicoPorId = {
      for (final t in topicosDoGrupo) t['id'].toString(): _chaveNome(t),
    };
    final subsDoGrupo = subtopicos
        .where(
          (s) => chaveTopicoPorId.containsKey((s['topicoId'] ?? '').toString()),
        )
        .toList();
    String chaveSub(Map s) =>
        '${chaveTopicoPorId[(s['topicoId'] ?? '').toString()]}||${_chaveNome(s)}';
    final subEstudado = <String, bool>{};
    for (final s in subsDoGrupo) {
      final k = chaveSub(s);
      subEstudado[k] = (subEstudado[k] ?? false) || s['estudado'] == true;
    }
    var mudouSubs = false;
    for (final s in subsDoGrupo) {
      if ((subEstudado[chaveSub(s)] ?? false) && s['estudado'] != true) {
        s['estudado'] = true;
        mudouSubs = true;
      }
    }

    if (mudouTopicos) await prefs.setString('ct_topicos', jsonEncode(topicos));
    if (mudouSubs) {
      await prefs.setString('ct_subtopicos', jsonEncode(subtopicos));
    }
  }

  /// Propaga o status de um tópico para os equivalentes nas matérias vinculadas.
  /// Retorna true se algum outro tópico foi alterado.
  static Future<bool> propagarTopicoEstudado(
    String topicoId,
    bool estudado,
  ) async {
    final prefs = await AppStorage.getInstance();
    final topicos = _ler(prefs, 'ct_topicos');
    final origem = topicos
        .where((t) => t['id'].toString() == topicoId)
        .firstOrNull;
    if (origem == null) return false;
    final irmas = await _materiasIrmas((origem['materiaId'] ?? '').toString());
    if (irmas.isEmpty) return false;
    final chave = _chaveNome(origem);
    var mudou = false;
    for (final t in topicos) {
      if (t['id'].toString() == topicoId) continue;
      if (!irmas.contains((t['materiaId'] ?? '').toString())) continue;
      if (_chaveNome(t) != chave) continue;
      if ((t['estudado'] == true) != estudado) {
        t['estudado'] = estudado;
        mudou = true;
      }
    }
    if (mudou) await prefs.setString('ct_topicos', jsonEncode(topicos));
    return mudou;
  }

  /// Propaga o status de um subtópico para os equivalentes nas matérias vinculadas.
  static Future<bool> propagarSubtopicoEstudado(
    String subtopicoId,
    bool estudado,
  ) async {
    final prefs = await AppStorage.getInstance();
    final topicos = _ler(prefs, 'ct_topicos');
    final subtopicos = _ler(prefs, 'ct_subtopicos');
    final origem = subtopicos
        .where((s) => s['id'].toString() == subtopicoId)
        .firstOrNull;
    if (origem == null) return false;
    final topicoOrigem = topicos
        .where(
          (t) => t['id'].toString() == (origem['topicoId'] ?? '').toString(),
        )
        .firstOrNull;
    if (topicoOrigem == null) return false;
    final irmas = await _materiasIrmas(
      (topicoOrigem['materiaId'] ?? '').toString(),
    );
    if (irmas.isEmpty) return false;

    final chaveTopico = _chaveNome(topicoOrigem);
    final topicosEquivalentes = {
      for (final t in topicos)
        if (irmas.contains((t['materiaId'] ?? '').toString()) &&
            _chaveNome(t) == chaveTopico)
          t['id'].toString(),
    };
    final chaveSub = _chaveNome(origem);
    var mudou = false;
    for (final s in subtopicos) {
      if (s['id'].toString() == subtopicoId) continue;
      if (!topicosEquivalentes.contains((s['topicoId'] ?? '').toString())) {
        continue;
      }
      if (_chaveNome(s) != chaveSub) continue;
      if ((s['estudado'] == true) != estudado) {
        s['estudado'] = estudado;
        mudou = true;
      }
    }
    if (mudou) await prefs.setString('ct_subtopicos', jsonEncode(subtopicos));
    return mudou;
  }

  /// IDs das OUTRAS matérias do mesmo vínculo de [materiaId].
  static Future<Set<String>> _materiasIrmas(String materiaId) async {
    final ids = await idsEquivalentes(materiaId);
    return ids.where((id) => id != materiaId).toSet();
  }

  // ───────────────────────── limpeza de cópias antigas ─────────────────────────

  /// Remove cópias criadas pelo vínculo antigo (id terminado em `_vinc`) que
  /// só duplicam uma matéria equivalente do MESMO edital e nunca foram usadas
  /// (sem sessões nem outros registros apontando para elas). O progresso de
  /// tópicos da cópia é incorporado à matéria mantida. Retorna quantas cópias
  /// foram removidas.
  static Future<int> removerCopiasRedundantes() async {
    final prefs = await AppStorage.getInstance();
    final materias = _ler(prefs, 'ct_materias');
    final topicos = _ler(prefs, 'ct_topicos');
    final subtopicos = _ler(prefs, 'ct_subtopicos');
    final sessoes = _ler(prefs, 'ct_sessoes');
    final referencias = _textoDeReferencias(prefs);

    bool emUso(String materiaId, Set<String> topicoIds) {
      if (sessoes.any((s) => (s['materiaId'] ?? '').toString() == materiaId)) {
        return true;
      }
      if (referencias.contains(materiaId)) return true;
      return topicoIds.any(
        (id) =>
            sessoes.any((s) => (s['topicoId'] ?? '').toString() == id) ||
            referencias.contains(id),
      );
    }

    final removerMaterias = <String>{};
    final removerTopicos = <String>{};
    var mudouTopicos = false;

    for (final copia in materias.where(
      (m) => m['id'].toString().endsWith('_vinc'),
    )) {
      final copiaId = copia['id'].toString();
      final chave = _chaveNome(copia);
      final mantida = materias.where((m) {
        final id = m['id'].toString();
        return id != copiaId &&
            !removerMaterias.contains(id) &&
            _concursoDa(m) == _concursoDa(copia) &&
            _chaveNome(m) == chave;
      }).firstOrNull;
      if (mantida == null) continue;

      final topicosCopia = topicos
          .where((t) => (t['materiaId'] ?? '').toString() == copiaId)
          .toList();
      final idsTopicosCopia = topicosCopia
          .map((t) => t['id'].toString())
          .toSet();
      if (emUso(copiaId, idsTopicosCopia)) continue;

      final topicosMantida = topicos
          .where(
            (t) =>
                (t['materiaId'] ?? '').toString() == mantida['id'].toString(),
          )
          .toList();
      for (final tc in topicosCopia) {
        if (tc['estudado'] != true) continue;
        final k = _chaveNome(tc);
        for (final tm in topicosMantida.where((t) => _chaveNome(t) == k)) {
          if (tm['estudado'] != true) {
            tm['estudado'] = true;
            mudouTopicos = true;
          }
        }
      }
      removerMaterias.add(copiaId);
      removerTopicos.addAll(idsTopicosCopia);
    }

    if (removerMaterias.isEmpty) return 0;

    await prefs.setString(
      'ct_materias',
      jsonEncode(
        materias
            .where((m) => !removerMaterias.contains(m['id'].toString()))
            .toList(),
      ),
    );
    if (mudouTopicos || removerTopicos.isNotEmpty) {
      await prefs.setString(
        'ct_topicos',
        jsonEncode(
          topicos
              .where((t) => !removerTopicos.contains(t['id'].toString()))
              .toList(),
        ),
      );
    }
    final subsRestantes = subtopicos
        .where(
          (s) => !removerTopicos.contains((s['topicoId'] ?? '').toString()),
        )
        .toList();
    if (subsRestantes.length != subtopicos.length) {
      await prefs.setString('ct_subtopicos', jsonEncode(subsRestantes));
    }
    return removerMaterias.length;
  }

  /// Texto único com os registros de domínio que podem citar matérias/tópicos
  /// (revisões, questões, flashcards…), para checar se um id ainda é usado.
  static String _textoDeReferencias(AppStorage prefs) {
    const colecoes = [
      'ct_revisoes',
      'ct_eventos',
      'ct_simulados',
      'ct_recursos',
      'ct_caderno_erros',
      'ct_questoes',
      'ct_flashcards',
    ];
    final sb = StringBuffer();
    for (final c in colecoes) {
      final bruto = prefs.getString(c);
      if (bruto != null) sb.write(bruto);
    }
    return sb.toString();
  }

  // ───────────────────────── vínculo por cópia (tela do edital) ─────────────────────────

  /// Copia a matéria [materiaOrigemId] (com tópicos/subtópicos) para o edital
  /// [concursoDestinoId] E já a coloca no mesmo vínculo da original, de modo
  /// que tempo e progresso passam a ser compartilhados. Retorna a matéria
  /// criada, ou null se a origem não existir ou o edital já tiver uma matéria
  /// do mesmo vínculo.
  static Future<Map<String, dynamic>?> vincularMateria({
    required String materiaOrigemId,
    required String concursoDestinoId,
  }) async {
    final prefs = await AppStorage.getInstance();
    final agora = DateTime.now();

    final materias = _ler(prefs, 'ct_materias');
    final topicos = _ler(prefs, 'ct_topicos');
    final subtopicos = _ler(prefs, 'ct_subtopicos');

    final materiaOrigem = materias
        .where((m) => m['id'].toString() == materiaOrigemId)
        .firstOrNull;
    if (materiaOrigem == null) return null;

    final vinculoOrigem = _vinculoDe(materiaOrigem);
    final jaTem = materias.any(
      (m) =>
          _concursoDa(m) == concursoDestinoId &&
          (m['id'].toString() == materiaOrigemId ||
              (vinculoOrigem != null && _vinculoDe(m) == vinculoOrigem)),
    );
    if (jaTem) return null;

    final vinculoId =
        vinculoOrigem ?? 'vinculo_${agora.microsecondsSinceEpoch}';
    materiaOrigem['vinculoId'] = vinculoId;

    final novaMateriaId = 'materia_${agora.microsecondsSinceEpoch}_vinc';
    final novaMateria = <String, dynamic>{
      'id': novaMateriaId,
      'concursoId': concursoDestinoId,
      'nome': materiaOrigem['nome'] ?? 'Matéria',
      'vinculoId': vinculoId,
    };
    materias.add(novaMateria);

    final topicosOrigem = topicos
        .where((t) => (t['materiaId'] ?? '').toString() == materiaOrigemId)
        .toList();
    final novosTopicosPorOrigemId = <String, String>{};
    for (final t in topicosOrigem) {
      final novoTopicoId =
          'topico_${agora.microsecondsSinceEpoch}_${novosTopicosPorOrigemId.length}_vinc';
      novosTopicosPorOrigemId[t['id'].toString()] = novoTopicoId;
      topicos.add({
        'id': novoTopicoId,
        'materiaId': novaMateriaId,
        'nome': t['nome'] ?? t['titulo'] ?? 'Tópico',
        'estudado': t['estudado'] == true,
      });
    }

    final novosSubtopicos = <Map<String, dynamic>>[];
    for (final s in subtopicos) {
      final novoTopicoId =
          novosTopicosPorOrigemId[(s['topicoId'] ?? '').toString()];
      if (novoTopicoId == null) continue;
      novosSubtopicos.add({
        'id':
            'subtopico_${agora.microsecondsSinceEpoch}_${novosSubtopicos.length}_vinc',
        'topicoId': novoTopicoId,
        'nome': s['nome'] ?? s['titulo'] ?? 'Subtópico',
        'estudado': s['estudado'] == true,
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
      if (d is List) {
        return d
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (e) {
      // Coleção salva em formato antigo/corrompido: trata como vazia — a
      // lista de matérias vinculáveis simplesmente fica sem essa fonte.
      logErroTratado('VinculoMateriasService._decodificarLista', e);
    }
    return [];
  }
}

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

  /// Compatibilidade: antigo nome de [mesclarCopiasDuplicadas].
  static Future<int> removerCopiasRedundantes() => mesclarCopiasDuplicadas();

  /// Coleções (além de sessões, tópicos e subtópicos) que guardam ids de
  /// matérias/tópicos e precisam apontar para a matéria mantida.
  static const _colecoesComReferencias = [
    'ct_revisoes',
    'ct_eventos',
    'ct_simulados',
    'ct_recursos',
    'ct_caderno_erros',
    'ct_questoes',
    'ct_flashcards',
    'ct_flashcard_decks',
    'ct_flashcard_log',
  ];

  static bool _mesmaMateria(
    Map copia,
    Map candidata,
    List<Map<String, dynamic>> topicos,
  ) {
    if (_chaveNome(copia) == _chaveNome(candidata)) return true;
    List<String> nomesTopicos(Map m) => [
      for (final t in topicos)
        if ((t['materiaId'] ?? '').toString() == m['id'].toString())
          (t['nome'] ?? t['titulo'] ?? '').toString(),
    ];
    return SimilaridadeMaterias.comparar(
          nomeA: (copia['nome'] ?? '').toString(),
          topicosA: nomesTopicos(copia),
          nomeB: (candidata['nome'] ?? '').toString(),
          topicosB: nomesTopicos(candidata),
        ).score >=
        SimilaridadeMaterias.limiarSugestao;
  }

  /// O vínculo antigo copiava a matéria para os outros editais, mesmo os que
  /// já tinham a mesma matéria, e deixava duas iguais no mesmo edital.
  ///
  /// Une cada cópia (id terminado em `_vinc`) à matéria equivalente do MESMO
  /// edital: o tempo de estudo (sessões), o progresso dos tópicos e demais
  /// registros passam para a matéria mantida e só depois a cópia some.
  /// Cópias sem equivalente no edital (matéria que o edital não tinha) ficam.
  /// Idempotente. Retorna quantas cópias foram unidas.
  static Future<int> mesclarCopiasDuplicadas() async {
    final prefs = await AppStorage.getInstance();
    final materias = _ler(prefs, 'ct_materias');
    if (!materias.any((m) => m['id'].toString().endsWith('_vinc'))) return 0;
    final topicos = _ler(prefs, 'ct_topicos');
    final subtopicos = _ler(prefs, 'ct_subtopicos');
    final sessoes = _ler(prefs, 'ct_sessoes');

    final idMateria = <String, String>{}; // cópia -> mantida
    final idTopico = <String, String>{}; // tópico da cópia -> tópico mantido
    final removerTopicos = <String>{};
    final removerSubtopicos = <String>{};
    var mudouTopicos = false;
    var mudouSubtopicos = false;

    for (final copia in materias.where(
      (m) => m['id'].toString().endsWith('_vinc'),
    )) {
      final copiaId = copia['id'].toString();
      if (idMateria.containsKey(copiaId)) continue;
      final candidatas =
          materias.where((m) {
            final id = m['id'].toString();
            return id != copiaId &&
                !idMateria.containsKey(id) &&
                _concursoDa(m) == _concursoDa(copia) &&
                _mesmaMateria(copia, m, topicos);
          }).toList()..sort((a, b) {
            final ca = a['id'].toString().endsWith('_vinc') ? 1 : 0;
            final cb = b['id'].toString().endsWith('_vinc') ? 1 : 0;
            return ca.compareTo(cb);
          });
      if (candidatas.isEmpty) continue;
      final mantida = candidatas.first;
      final mantidaId = mantida['id'].toString();
      idMateria[copiaId] = mantidaId;

      if (_vinculoDe(mantida) == null && _vinculoDe(copia) != null) {
        mantida['vinculoId'] = _vinculoDe(copia);
      }

      final topicosMantida = topicos
          .where((t) => (t['materiaId'] ?? '').toString() == mantidaId)
          .toList();
      final topicosCopia = topicos
          .where((t) => (t['materiaId'] ?? '').toString() == copiaId)
          .toList();
      for (final tc in topicosCopia) {
        final tcId = tc['id'].toString();
        final par = topicosMantida
            .where((t) => _chaveNome(t) == _chaveNome(tc))
            .firstOrNull;
        if (par == null) {
          // Conteúdo que só existia na cópia: passa a fazer parte da mantida.
          tc['materiaId'] = mantidaId;
          topicosMantida.add(tc);
          mudouTopicos = true;
          continue;
        }
        idTopico[tcId] = par['id'].toString();
        if (tc['estudado'] == true && par['estudado'] != true) {
          par['estudado'] = true;
        }
        removerTopicos.add(tcId);
        mudouTopicos = true;
        final subsPar = subtopicos
            .where(
              (s) => (s['topicoId'] ?? '').toString() == par['id'].toString(),
            )
            .toList();
        for (final sc in subtopicos.where(
          (s) => (s['topicoId'] ?? '').toString() == tcId,
        )) {
          final igual = subsPar
              .where((s) => _chaveNome(s) == _chaveNome(sc))
              .firstOrNull;
          if (igual == null) {
            sc['topicoId'] = par['id'];
            subsPar.add(sc);
          } else {
            if (sc['estudado'] == true) igual['estudado'] = true;
            removerSubtopicos.add(sc['id'].toString());
          }
          mudouSubtopicos = true;
        }
      }
    }

    if (idMateria.isEmpty) return 0;

    // Sessões (tempo estudado) passam para a matéria mantida.
    final nomePorId = {for (final m in materias) m['id'].toString(): m['nome']};
    var mudouSessoes = false;
    for (final s in sessoes) {
      final antigaMateria = (s['materiaId'] ?? '').toString();
      final nova = idMateria[antigaMateria];
      if (nova != null) {
        s['materiaId'] = nova;
        if (s['materiaNome'] != null) s['materiaNome'] = nomePorId[nova];
        mudouSessoes = true;
      }
      final novoTopico = idTopico[(s['topicoId'] ?? '').toString()];
      if (novoTopico != null) {
        s['topicoId'] = novoTopico;
        mudouSessoes = true;
      }
    }

    // Demais registros que citam os ids antigos.
    final trocas = {...idMateria, ...idTopico};
    for (final colecao in _colecoesComReferencias) {
      final bruto = prefs.getString(colecao);
      if (bruto == null || bruto.isEmpty) continue;
      var novo = bruto;
      trocas.forEach((de, para) {
        novo = novo.replaceAll('"$de"', '"$para"');
      });
      if (novo != bruto) await prefs.setString(colecao, novo);
    }

    // Grava na ordem que nunca deixa referência órfã: primeiro quem passa a
    // apontar para a mantida, por último a remoção das cópias.
    if (mudouSessoes) await prefs.setString('ct_sessoes', jsonEncode(sessoes));
    if (mudouTopicos) {
      await prefs.setString(
        'ct_topicos',
        jsonEncode(
          topicos
              .where((t) => !removerTopicos.contains(t['id'].toString()))
              .toList(),
        ),
      );
    }
    if (mudouSubtopicos) {
      await prefs.setString(
        'ct_subtopicos',
        jsonEncode(
          subtopicos
              .where((s) => !removerSubtopicos.contains(s['id'].toString()))
              .toList(),
        ),
      );
    }
    await prefs.setString(
      'ct_materias',
      jsonEncode(
        materias
            .where((m) => !idMateria.containsKey(m['id'].toString()))
            .toList(),
      ),
    );
    return idMateria.length;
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

    // Se o edital de destino já tem a mesma matéria, não cria cópia: une as
    // duas (tempo e progresso passam a ser compartilhados).
    final equivalente = materias
        .where(
          (m) =>
              _concursoDa(m) == concursoDestinoId &&
              m['id'].toString() != materiaOrigemId &&
              _mesmaMateria(materiaOrigem, m, topicos),
        )
        .firstOrNull;
    if (equivalente != null) {
      final vinculoId = await unirMaterias([
        materiaOrigemId,
        equivalente['id'].toString(),
      ]);
      if (vinculoId == null) return null;
      final atualizadas = _ler(prefs, 'ct_materias');
      return atualizadas
          .where((m) => m['id'].toString() == equivalente['id'].toString())
          .firstOrNull;
    }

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

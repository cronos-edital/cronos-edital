import 'dart:typed_data';

import '../flashcards_srs.dart' as srs;
import '../srs/revlog.dart';
import '../srs/srs_config.dart';
import 'anki_template.dart';
import 'apkg_leitor.dart';
import 'midia_flashcards.dart';

/// Resultado da conversão de uma coleção do Anki em baralhos/cards do app.
class ImportacaoAnki {
  ImportacaoAnki({
    required this.decksNovos,
    required this.cardsNovos,
    required this.log,
    required this.midias,
    required this.duplicados,
    required this.semConteudo,
    required this.tiposIgnorados,
    required this.midiaIgnorada,
    required this.revisoes,
    this.agendadosSemHistorico = 0,
    this.midiaAusente = 0,
  });

  final List<Map<String, dynamic>> decksNovos;
  final List<Map<String, dynamic>> cardsNovos;
  final List<Map<String, dynamic>> log;

  /// Mídia usada pelos cards novos (nome no app → bytes).
  final Map<String, Uint8List> midias;

  /// Cards que já tinham sido importados antes (mesma nota e ordem).
  final int duplicados;
  final int semConteudo;

  /// Nomes de tipos de nota que o app não mostra (ex.: Image Occlusion).
  final Set<String> tiposIgnorados;
  final int midiaIgnorada;
  final int revisoes;

  /// Cards agendados pelo estado atual (sem histórico de revisões).
  final int agendadosSemHistorico;

  /// Cards com imagem/áudio cuja mídia não veio (importação direta).
  final int midiaAusente;

  /// Copia só com os cards de [ids]: mantém os baralhos necessários (e os
  /// pais), o histórico e a mídia desses cards.
  ImportacaoAnki apenas(Set<String> ids) {
    final cards = [
      for (final c in cardsNovos)
        if (ids.contains(c['id'])) c,
    ];
    if (cards.length == cardsNovos.length) return this;
    final porId = {for (final d in decksNovos) d['id'].toString(): d};
    final decksUsados = <String>{};
    for (final c in cards) {
      String? atual = c['deckId']?.toString();
      while (atual != null && porId.containsKey(atual)) {
        if (!decksUsados.add(atual)) break;
        atual = porId[atual]!['parentId']?.toString();
      }
    }
    final nomesMidia = <String>{
      for (final c in cards) ...?(c['midias'] as List?)?.map((e) => '$e'),
    };
    final logFiltrado = [
      for (final l in log)
        if (ids.contains(l['cardId']?.toString())) l,
    ];
    final proporcao = cardsNovos.isEmpty
        ? 0.0
        : cards.length / cardsNovos.length;
    final semHistorico = agendadosSemHistorico == 0
        ? 0
        : (agendadosSemHistorico * proporcao).round();
    return ImportacaoAnki(
      decksNovos: [
        for (final d in decksNovos)
          if (decksUsados.contains(d['id'].toString())) d,
      ],
      cardsNovos: cards,
      log: logFiltrado,
      midias: {
        for (final e in midias.entries)
          if (nomesMidia.contains(e.key)) e.key: e.value,
      },
      duplicados: duplicados,
      semConteudo: semConteudo,
      tiposIgnorados: tiposIgnorados,
      midiaIgnorada: midiaIgnorada,
      revisoes: semHistorico > 0
          ? (revisoes * proporcao).round()
          : logFiltrado.length,
      agendadosSemHistorico: semHistorico,
      midiaAusente: midiaAusente == 0
          ? 0
          : cards
                .where((c) => (c['midias'] as List?)?.isNotEmpty == true)
                .length,
    );
  }

  int get suspensos => cardsNovos.where((c) => c['suspended'] == true).length;
  int get comMidia => cardsNovos
      .where((c) => (c['midias'] as List?)?.isNotEmpty == true)
      .length;
}

bool _tipoSemSuporte(TipoNotaAnki t) =>
    t.nome.toLowerCase().contains('image occlusion') ||
    t.templates.any((x) => x.frente.contains('anki.imageOcclusion'));

String _chave(String guid, int ord) => '$guid#$ord';

/// Converte a coleção para o formato do app. Não grava nada: devolve o que
/// deve ser acrescentado. Subbaralhos do Anki viram subbaralhos (`parentId`);
/// baralhos com o mesmo nome no mesmo nível são reaproveitados.
ImportacaoAnki converterColecaoAnki(
  ColecaoAnki col, {
  required String concursoId,
  required List<Map<String, dynamic>> decksExistentes,
  required List<Map<String, dynamic>> cardsExistentes,
  required SrsConfig config,
  String nomePadrao = 'Anki',
  DateTime? agora,
}) {
  final instante = agora ?? DateTime.now();
  final semente = instante.microsecondsSinceEpoch;

  // Baralhos do app deste concurso, por (pai, nome).
  final porPaiNome = <String, Map<String, dynamic>>{};
  String k(String? pai, String nome) =>
      '${pai ?? ''}\u0000${nome.toLowerCase()}';
  for (final d in decksExistentes) {
    if (d['concursoId']?.toString() != concursoId) continue;
    porPaiNome[k(
          d['parentId']?.toString(),
          '${d['nome'] ?? d['name'] ?? ''}',
        )] =
        d;
  }
  final decksNovos = <Map<String, dynamic>>[];
  var ordem = decksExistentes.length;
  var seqDeck = 0;
  String garantirCaminho(List<String> caminho) {
    String? pai;
    for (final parte in caminho) {
      final nome = parte.trim().isEmpty ? nomePadrao : parte.trim();
      final existente = porPaiNome[k(pai, nome)];
      if (existente != null) {
        pai = existente['id'].toString();
        continue;
      }
      final novo = <String, dynamic>{
        'id': 'deck_anki_${semente}_${seqDeck++}',
        'concursoId': concursoId,
        'nome': nome,
        'parentId': pai,
        'order': ordem++,
        'origem': 'anki',
      };
      decksNovos.add(novo);
      porPaiNome[k(pai, nome)] = novo;
      pai = novo['id'] as String;
    }
    return pai!;
  }

  final jaImportados = <String>{
    for (final c in cardsExistentes)
      if (c['concursoId']?.toString() == concursoId && c['anki'] is Map)
        _chave(
          '${c['anki']['guid']}',
          (c['anki']['ord'] as num?)?.toInt() ?? 0,
        ),
  };

  final notas = {for (final n in col.notas) n.id: n};
  final renomear = <String, String>{
    for (final e in col.midia.entries)
      e.key: MidiaFlashcards.nomePorConteudo(e.key, e.value),
  };
  final midiasUsadas = <String, Uint8List>{};
  final cardsNovos = <Map<String, dynamic>>[];
  final log = <Map<String, dynamic>>[];
  final tiposIgnorados = <String>{};
  var duplicados = 0, semConteudo = 0, revisoes = 0, seqCard = 0;
  var agendadosSemHistorico = 0;

  final cardsOrdenados = [...col.cards]
    ..sort((a, b) {
      final n = a.notaId.compareTo(b.notaId);
      return n != 0 ? n : a.ord.compareTo(b.ord);
    });
  for (final c in cardsOrdenados) {
    final nota = notas[c.notaId];
    final tipo = nota == null ? null : col.tipos[nota.tipoId];
    if (nota == null || tipo == null) {
      semConteudo++;
      continue;
    }
    if (_tipoSemSuporte(tipo)) {
      tiposIgnorados.add(tipo.nome);
      continue;
    }
    if (jaImportados.contains(_chave(nota.guid, c.ord))) {
      duplicados++;
      continue;
    }
    final template = tipo.cloze
        ? (tipo.templates.isEmpty ? null : tipo.templates.first)
        : (c.ord < tipo.templates.length ? tipo.templates[c.ord] : null);
    if (template == null) {
      semConteudo++;
      continue;
    }
    final campos = <String, String>{
      for (var i = 0; i < tipo.campos.length; i++)
        tipo.campos[i]: i < nota.campos.length ? nota.campos[i] : '',
    };
    final caminho = col.baralhos[c.baralhoId] ?? [nomePadrao];
    final ctx = ContextoTemplate(
      campos: campos,
      tags: nota.tags,
      baralho: caminho,
      nomeCard: template.nome,
      nomeTipo: tipo.nome,
      clozeAlvo: tipo.cloze ? c.ord + 1 : null,
    );
    final r = renderizarCard(
      templateFrente: template.frente,
      templateVerso: template.verso,
      ctx: ctx,
    );
    if (frenteVazia(r.frente)) {
      semConteudo++;
      continue;
    }
    final frente = renomearMidias(r.frente, renomear);
    final verso = renomearMidias(r.verso, renomear);
    final usadas = {
      ...midiasReferenciadas(frente),
      ...midiasReferenciadas(verso),
    };
    for (final nome in usadas) {
      final original = renomear.entries
          .where((e) => e.value == nome)
          .map((e) => e.key)
          .firstOrNull;
      final b = original == null ? null : col.midia[original];
      if (b != null) midiasUsadas[nome] = b;
    }
    final deckId = garantirCaminho(
      caminho.length == 1 && caminho.first == 'Default'
          ? [nomePadrao]
          : caminho,
    );
    final card = <String, dynamic>{
      'id': 'card_anki_${semente}_${seqCard++}',
      'concursoId': concursoId,
      'deckId': deckId,
      'type': 'flip',
      'front': frente,
      'back': verso,
      'formato': 'html',
      'createdAt': instante.toIso8601String(),
      'srs': srs.initSrs(),
      'origem': 'anki',
      if (nota.tags.isNotEmpty) 'tags': nota.tags,
      if (usadas.isNotEmpty) 'midias': usadas.toList(),
      if (c.suspenso) 'suspended': true,
      'anki': {'guid': nota.guid, 'ord': c.ord, 'cid': c.id, 'tipo': tipo.nome},
    };
    final historico = col.revlog[c.id];
    final direto = historico == null || historico.isEmpty
        ? srsDoEstadoAnki(c, agora: instante)
        : null;
    if (direto != null) {
      card['srs'] = direto;
      revisoes += c.revisoes ?? 0;
      agendadosSemHistorico++;
    }
    if (historico != null && historico.isNotEmpty) {
      final aplicado = aplicarHistoricoImportado(
        card: card,
        historico: [
          for (final h in historico) (rating: h.rating, quando: h.quando),
        ],
        config: config,
        concursoId: concursoId,
      );
      card['srs'] = aplicado.srs;
      log.addAll(aplicado.log);
      revisoes += historico.length;
    }
    cardsNovos.add(card);
    jaImportados.add(_chave(nota.guid, c.ord));
  }
  return ImportacaoAnki(
    decksNovos: decksNovos,
    cardsNovos: cardsNovos,
    log: log,
    midias: midiasUsadas,
    duplicados: duplicados,
    semConteudo: semConteudo,
    tiposIgnorados: tiposIgnorados,
    midiaIgnorada: col.midiaIgnorada,
    revisoes: revisoes,
    agendadosSemHistorico: agendadosSemHistorico,
    midiaAusente: col.formato == FormatoApkg.ankidroid
        ? cardsNovos
              .where((c) => (c['midias'] as List?)?.isNotEmpty == true)
              .length
        : 0,
  );
}

String _dia(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Agendamento a partir do estado atual de um card (sem revlog), como o
/// AnkiDroid informa: intervalo, fator, revisões e, nas versões recentes,
/// estado FSRS e data da última revisão. Devolve `null` para cards novos ou
/// sem dados suficientes.
Map<String, dynamic>? srsDoEstadoAnki(CardAnki c, {DateTime? agora}) {
  if (c.tipo == 0) return null;
  final hoje = agora ?? DateTime.now();
  final ultima = c.ultimaRevisao;
  final ivl = c.intervalo < 0 ? 0 : c.intervalo;
  final revisao = c.tipo == 2;
  // Sem data da última revisão não dá para saber quando vence: o card fica
  // para hoje e o primeiro estudo no app reagenda.
  final proxima = ultima == null
      ? hoje
      : (revisao ? ultima.add(Duration(days: ivl)) : ultima);
  final base = srs.initSrs();
  base['status'] = revisao ? 'review' : 'learning';
  base['ease'] = c.fator > 0 ? c.fator / 1000 : 2.5;
  base['interval'] = revisao ? ivl : 0;
  base['reviews'] = c.revisoes ?? 0;
  base['lapses'] = c.lapsos ?? 0;
  base['lastReview'] = ultima?.toIso8601String();
  base['nextReview'] = _dia(proxima.isBefore(hoje) ? hoje : proxima);
  final s = c.estabilidade, d = c.dificuldade;
  if (s != null && d != null && s > 0 && ultima != null) {
    base['fsrs'] = {
      'state': revisao ? 2 : (c.tipo == 3 ? 3 : 1),
      'step': 0,
      'stability': s,
      'difficulty': d,
      'due': proxima.toUtc().toIso8601String(),
      'lastReview': ultima.toUtc().toIso8601String(),
    };
    base['algoritmo'] = AlgoritmoSrs.fsrs.id;
  }
  return base;
}

import 'dart:math' as math;

import '../flashcards_srs.dart' as srs;
import 'fsrs.dart';
import 'srs_config.dart';

/// Log de revisões de flashcards (coleção `ct_flashcard_log`).
///
/// Cada resposta grava uma entrada. Campos legados (sempre presentes):
/// `id`, `concursoId`, `deckId`, `cardId`, `quality`, `correct`, `data`,
/// `createdAt`. Campos novos (issue #74), todos opcionais na leitura:
///
/// - `rating` — nota 1–4 (Again/Hard/Good/Easy);
/// - `algoritmo` — `sm2` | `fsrs`;
/// - `estadoAnterior` — `new` | `learning` | `review`;
/// - `intervaloAnterior` / `intervaloNovo` — dias;
/// - `diasDesdeUltima` — dias desde a revisão anterior do card (ou null);
/// - `stability` / `difficulty` — estado FSRS após a resposta;
/// - `duracaoMs` — tempo entre exibir o card e responder;
/// - `origem` — `app` | `anki`.
class RevlogEntrada {
  RevlogEntrada({
    required this.cardId,
    required this.rating,
    required this.quando,
    this.estadoAnterior,
    this.diasDesdeUltima,
    this.duracaoMs,
  });

  final String cardId;
  final int rating;
  final DateTime quando;
  final String? estadoAnterior;
  final int? diasDesdeUltima;
  final int? duracaoMs;

  /// Converte uma linha do log; devolve `null` para entradas inválidas.
  static RevlogEntrada? fromMap(Map raw) {
    final cardId = raw['cardId']?.toString();
    if (cardId == null || cardId.isEmpty) return null;
    final quando = DateTime.tryParse(
      (raw['createdAt'] ?? raw['data'] ?? '').toString(),
    );
    if (quando == null) return null;
    final r = raw['rating'];
    final rating = r is num && r >= 1 && r <= 4
        ? r.toInt()
        : srs.ratingDeQualidade((raw['quality'] ?? 'good').toString());
    final dias = raw['diasDesdeUltima'];
    final dur = raw['duracaoMs'];
    return RevlogEntrada(
      cardId: cardId,
      rating: rating,
      quando: quando,
      estadoAnterior: raw['estadoAnterior']?.toString(),
      diasDesdeUltima: dias is num ? dias.toInt() : null,
      duracaoMs: dur is num ? dur.toInt() : null,
    );
  }
}

/// Monta a entrada de log completa para uma resposta.
Map<String, dynamic> montarEntradaLog({
  required String concursoId,
  required Map cardAntes,
  required Map<String, dynamic> srsDepois,
  required String quality,
  required bool correto,
  required DateTime agora,
  int? duracaoMs,
  String origem = 'app',
}) {
  final antes = cardAntes['srs'] is Map
      ? Map<String, dynamic>.from(cardAntes['srs'] as Map)
      : srs.initSrs();
  final ultima = DateTime.tryParse(antes['lastReview']?.toString() ?? '');
  final fsrsDepois = FsrsCard.fromJson(srsDepois['fsrs']);
  return {
    'id': 'fclog_${agora.microsecondsSinceEpoch}',
    'concursoId': concursoId,
    'deckId': cardAntes['deckId'],
    'cardId': cardAntes['id'],
    'quality': quality,
    'rating': srs.ratingDeQualidade(quality),
    'correct': correto,
    'data': agora.toIso8601String().substring(0, 10),
    'createdAt': agora.toIso8601String(),
    'algoritmo': srsDepois['algoritmo'] ?? AlgoritmoSrs.sm2.id,
    'estadoAnterior': (antes['status'] ?? 'new').toString(),
    'intervaloAnterior': antes['interval'] is num ? antes['interval'] : 0,
    'intervaloNovo': srsDepois['interval'] is num ? srsDepois['interval'] : 0,
    'diasDesdeUltima': ultima == null
        ? null
        : math.max(0, agora.difference(ultima).inDays),
    if (fsrsDepois != null && srsDepois['algoritmo'] == AlgoritmoSrs.fsrs.id)
      'stability': fsrsDepois.stability,
    if (fsrsDepois != null && srsDepois['algoritmo'] == AlgoritmoSrs.fsrs.id)
      'difficulty': fsrsDepois.difficulty,
    'duracaoMs': ?duracaoMs,
    'origem': origem,
  };
}

/// Agrupa o log por card, já convertido e ordenado por data.
Map<String, List<RevlogEntrada>> revlogPorCard(Iterable<dynamic> log) {
  final porCard = <String, List<RevlogEntrada>>{};
  for (final item in log) {
    if (item is! Map) continue;
    final e = RevlogEntrada.fromMap(item);
    if (e == null) continue;
    porCard.putIfAbsent(e.cardId, () => []).add(e);
  }
  for (final lista in porCard.values) {
    lista.sort((a, b) => a.quando.compareTo(b.quando));
  }
  return porCard;
}

/// Recalcula o estado FSRS de todos os cards a partir do log (exato quando
/// há histórico; conversão aproximada do SM-2 quando não há).
///
/// Não altera os campos do SM-2 (`ease`), só acrescenta/atualiza
/// `srs.fsrs`, `status`, `interval` e `nextReview`. Retorna quantos cards
/// foram reconstruídos pelo histórico.
({List<Map<String, dynamic>> cards, int peloHistorico, int aproximados})
migrarCardsParaFsrs(
  List<Map<String, dynamic>> cards,
  Iterable<dynamic> log,
  SrsConfig config, {
  DateTime? agora,
}) {
  final now = agora ?? DateTime.now();
  final porCard = revlogPorCard(log);
  final sched = config.scheduler(fuzz: false);
  var peloHistorico = 0;
  var aproximados = 0;
  final saida = <Map<String, dynamic>>[];
  for (final original in cards) {
    final card = Map<String, dynamic>.from(original);
    final atual = card['srs'] is Map
        ? Map<String, dynamic>.from(card['srs'] as Map)
        : srs.initSrs();
    final historico = porCard[card['id']?.toString()] ?? const [];
    FsrsCard estado;
    if (historico.isNotEmpty) {
      estado = sched.reschedule(
        historico.map(
          (e) =>
              (rating: FsrsRating.fromValue(e.rating), when: e.quando.toUtc()),
        ),
      );
      peloHistorico++;
    } else if (atual['status'] != null && atual['status'] != 'new') {
      estado = srs.estadoFsrsInicialDeSm2(atual, config: config, agora: now);
      aproximados++;
    } else {
      saida.add(card);
      continue;
    }
    atual['fsrs'] = estado.toJson();
    if (historico.isNotEmpty) {
      atual['status'] = estado.state == FsrsState.review
          ? 'review'
          : 'learning';
      final dueLocal = estado.due.toLocal();
      atual['nextReview'] =
          '${dueLocal.year.toString().padLeft(4, '0')}-'
          '${dueLocal.month.toString().padLeft(2, '0')}-'
          '${dueLocal.day.toString().padLeft(2, '0')}';
      final last = estado.lastReview;
      if (last != null) {
        atual['interval'] = math.max(0, estado.due.difference(last).inDays);
      }
    }
    card['srs'] = atual;
    saida.add(card);
  }
  return (cards: saida, peloHistorico: peloHistorico, aproximados: aproximados);
}

/// Estatísticas de retenção real a partir do log.
class RetencaoPeriodo {
  const RetencaoPeriodo({
    required this.revisoes,
    required this.revisoesMaduras,
    required this.acertosMaduros,
    required this.tempoMedioMs,
  });

  /// Total de respostas no período.
  final int revisoes;

  /// Respostas a cards já em revisão (não aprendizado) — base da retenção.
  final int revisoesMaduras;
  final int acertosMaduros;
  final int? tempoMedioMs;

  /// Retenção real (0–1) ou `null` sem dados suficientes.
  double? get retencao =>
      revisoesMaduras == 0 ? null : acertosMaduros / revisoesMaduras;
}

RetencaoPeriodo calcularRetencao(
  Iterable<dynamic> log, {
  required DateTime desde,
  DateTime? ate,
}) {
  final fim = ate ?? DateTime.now();
  var total = 0;
  var maduras = 0;
  var acertos = 0;
  var somaTempo = 0;
  var comTempo = 0;
  for (final item in log) {
    if (item is! Map) continue;
    final e = RevlogEntrada.fromMap(item);
    if (e == null) continue;
    if (e.quando.isBefore(desde) || e.quando.isAfter(fim)) continue;
    total++;
    if (e.duracaoMs != null && e.duracaoMs! > 0) {
      somaTempo += e.duracaoMs!;
      comTempo++;
    }
    final madura =
        e.estadoAnterior == 'review' ||
        (e.estadoAnterior == null && (e.diasDesdeUltima ?? 0) >= 1);
    if (!madura) continue;
    maduras++;
    if (e.rating > 1) acertos++;
  }
  return RetencaoPeriodo(
    revisoes: total,
    revisoesMaduras: maduras,
    acertosMaduros: acertos,
    tempoMedioMs: comTempo == 0 ? null : (somaTempo / comTempo).round(),
  );
}

/// Projeção de quantos cards vencem em cada um dos próximos [dias] dias
/// (chave `yyyy-MM-dd`), usada pela Agenda. Cards atrasados contam hoje.
Map<String, int> projetarCargaFlashcards(
  Iterable<dynamic> cards, {
  int dias = 30,
  DateTime? hoje,
}) {
  final base = hoje ?? DateTime.now();
  final inicio = DateTime(base.year, base.month, base.day);
  String key(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
  final hojeKey = key(inicio);
  final resultado = <String, int>{
    for (var i = 0; i < dias; i++) key(inicio.add(Duration(days: i))): 0,
  };
  for (final c in cards) {
    if (c is! Map || c['suspended'] == true) continue;
    // Baralho estudado no AnkiDroid: o agendamento é dele (DOCS/ANKIDROID.md).
    if (c['estudoExterno'] != null) continue;
    final s = c['srs'];
    final next = s is Map ? s['nextReview']?.toString() : null;
    final status = s is Map ? s['status'] : null;
    String alvo;
    if (status == null || status == 'new' || next == null || next.isEmpty) {
      alvo = hojeKey;
    } else {
      final k = next.length >= 10 ? next.substring(0, 10) : next;
      alvo = k.compareTo(hojeKey) < 0 ? hojeKey : k;
    }
    if (resultado.containsKey(alvo)) {
      resultado[alvo] = resultado[alvo]! + 1;
    }
  }
  return resultado;
}

/// Aplica um histórico importado (ex.: `revlog` do Anki) a um card recém
/// criado: devolve o `srs` reconstruído pelo FSRS (estado exato) com os
/// campos comuns preenchidos, e as entradas de log correspondentes.
({Map<String, dynamic> srs, List<Map<String, dynamic>> log})
aplicarHistoricoImportado({
  required Map<String, dynamic> card,
  required List<({int rating, DateTime quando})> historico,
  required SrsConfig config,
  required String concursoId,
  String origem = 'anki',
}) {
  final base = srs.initSrs();
  if (historico.isEmpty) return (srs: base, log: const []);
  final ordenado = [...historico]..sort((a, b) => a.quando.compareTo(b.quando));
  final sched = config.scheduler(fuzz: false);
  var estado = FsrsCard.novo(ordenado.first.quando.toUtc());
  var lapses = 0;
  final log = <Map<String, dynamic>>[];
  DateTime? anterior;
  var i = 0;
  for (final h in ordenado) {
    final quando = h.quando.toUtc();
    final estadoAntes = estado.lastReview == null
        ? 'new'
        : (estado.state == FsrsState.review ? 'review' : 'learning');
    if (h.rating == 1 && estado.state == FsrsState.review) lapses++;
    estado = sched.review(estado, FsrsRating.fromValue(h.rating), quando);
    final local = quando.toLocal();
    log.add({
      'id': 'fclog_imp_${card['id']}_${i++}',
      'concursoId': concursoId,
      'deckId': card['deckId'],
      'cardId': card['id'],
      'quality': const ['again', 'hard', 'good', 'easy'][h.rating - 1],
      'rating': h.rating,
      'correct': h.rating > 1,
      'data': local.toIso8601String().substring(0, 10),
      'createdAt': local.toIso8601String(),
      'algoritmo': AlgoritmoSrs.fsrs.id,
      'estadoAnterior': estadoAntes,
      'diasDesdeUltima': anterior == null
          ? null
          : math.max(0, quando.difference(anterior).inDays),
      'stability': estado.stability,
      'difficulty': estado.difficulty,
      'origem': origem,
    });
    anterior = quando;
  }
  final dueLocal = estado.due.toLocal();
  base['status'] = estado.state == FsrsState.review ? 'review' : 'learning';
  base['reviews'] = ordenado.length;
  base['lapses'] = lapses;
  base['lastReview'] = estado.lastReview?.toLocal().toIso8601String();
  base['interval'] = math.max(
    0,
    estado.due.difference(estado.lastReview!).inDays,
  );
  base['nextReview'] =
      '${dueLocal.year.toString().padLeft(4, '0')}-'
      '${dueLocal.month.toString().padLeft(2, '0')}-'
      '${dueLocal.day.toString().padLeft(2, '0')}';
  base['fsrs'] = estado.toJson();
  base['algoritmo'] = AlgoritmoSrs.fsrs.id;
  return (srs: base, log: log);
}

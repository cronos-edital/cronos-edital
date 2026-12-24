/// Núcleo de flashcards: repetição espaçada (SM-2 clássico ou FSRS-6) e
/// métricas. O SM-2 é o porte fiel do antigo flashcards.js; o FSRS vive em
/// `srs/fsrs.dart`. Android, web/PWA e desktop (Linux/Windows/macOS)
/// compilam este mesmo arquivo, então todas as plataformas calculam o mesmo
/// resultado — não existe mais uma implementação paralela em JavaScript.
library;

import 'srs/fsrs.dart';
import 'srs/srs_config.dart';

String _hojeKey([DateTime? data]) {
  final d = data ?? DateTime.now();
  return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

String _addDaysKey(int dias) {
  final d = DateTime.now().add(Duration(days: dias));
  return _hojeKey(d);
}

/// srs "zerado" de um card recém-criado — mesmos campos do desktop.
Map<String, dynamic> initSrs() {
  return {
    'status': 'new',
    'ease': 2.5,
    'interval': 0,
    'reviews': 0,
    'lapses': 0,
    'nextReview': null,
    'lastReview': null,
  };
}

Map<String, dynamic> _srsDoCard(Map card) {
  final srs = card['srs'];
  return srs is Map ? Map<String, dynamic>.from(srs) : initSrs();
}

/// Um card está "pendente" (devido pra revisão) se nunca foi revisado, ou
/// se a data de próxima revisão já chegou.
bool isDue(Map card) {
  if (card['suspended'] == true) return false;
  // Card de baralho estudado no AnkiDroid: quem agenda é ele.
  if (card['estudoExterno'] != null) return false;
  final srs = _srsDoCard(card);
  final status = srs['status'];
  if (status == null || status == 'new') return true;
  final nextReview = srs['nextReview'];
  if (nextReview == null || nextReview.toString().isEmpty) return true;
  final str = nextReview.toString();
  final nextKey = str.length >= 10 ? str.substring(0, 10) : str;
  return nextKey.compareTo(_hojeKey()) <= 0;
}

/// Rótulo legível do status atual do card, para telas de gerenciamento.
String statusLegivel(Map card) {
  if (card['suspended'] == true) return 'Suspenso';
  final srs = _srsDoCard(card);
  switch (srs['status']) {
    case 'learning':
      return 'Aprendendo';
    case 'review':
      return 'Em revisão';
    case 'new':
    default:
      return 'Novo';
  }
}

/// Aplica a resposta do usuário ('again' | 'hard' | 'good' | 'easy') ao
/// srs atual do card e devolve o novo srs.
///
/// [algoritmo] decide entre SM-2 e FSRS (padrão: configuração global em
/// [SrsConfig.atual]). Os dois algoritmos mantêm os campos comuns
/// (`status`, `interval`, `nextReview`, `reviews`, `lapses`, `lastReview`)
/// atualizados, e o FSRS guarda o estado de memória em `srs['fsrs']` sem
/// apagar o `ease` do SM-2 — trocar de algoritmo não perde dados.
Map<String, dynamic> reviewSrs(
  Map card,
  String quality, {
  AlgoritmoSrs? algoritmo,
  SrsConfig? config,
  DateTime? agora,
  bool fuzz = true,
}) {
  final cfg = config ?? SrsConfig.atual.value;
  final alg = algoritmo ?? cfg.algoritmo;
  if (alg == AlgoritmoSrs.fsrs) {
    return _reviewFsrs(card, quality, cfg, agora ?? DateTime.now(), fuzz);
  }
  return _reviewSm2(card, quality);
}

/// Estado FSRS do card; se ainda não existir, converte a partir do SM-2.
FsrsCard fsrsDoCard(Map card, {SrsConfig? config, DateTime? agora}) {
  final srs = _srsDoCard(card);
  final existente = FsrsCard.fromJson(srs['fsrs']);
  if (existente != null) return existente;
  return estadoFsrsInicialDeSm2(srs, config: config, agora: agora);
}

/// Conversão aproximada SM-2 → FSRS para cards sem histórico detalhado.
///
/// Estabilidade: valor S cujo intervalo FSRS (na retenção configurada) é o
/// intervalo atual do SM-2. Dificuldade: mapeia o `ease` (1,3–3,0) para
/// 9–3 na escala 1–10 do FSRS. Quando há log de revisões, prefira
/// [FsrsScheduler.reschedule], que é exato.
FsrsCard estadoFsrsInicialDeSm2(Map srs, {SrsConfig? config, DateTime? agora}) {
  final now = (agora ?? DateTime.now()).toUtc();
  final status = srs['status'];
  final interval = srs['interval'] is num
      ? (srs['interval'] as num).toDouble()
      : 0.0;
  if (status == null || status == 'new' || interval < 1) {
    return FsrsCard.novo(now);
  }
  final cfg = config ?? SrsConfig.atual.value;
  final ease = srs['ease'] is num ? (srs['ease'] as num).toDouble() : 2.5;
  final sched = cfg.scheduler(fuzz: false);
  // intervalo = S * k  =>  S = intervalo / k, com k = intervalo(S=1).
  final k = sched.predizerIntervaloContinuo(1.0);
  final estabilidade = (interval / k).clamp(fsrsStabilityMin, 36500.0);
  final dificuldade = (5.0 - (ease - 2.5) * 4.0).clamp(1.0, 10.0);
  final last =
      DateTime.tryParse(srs['lastReview']?.toString() ?? '')?.toUtc() ??
      now.subtract(Duration(days: interval.round()));
  final nextKey = srs['nextReview']?.toString();
  final due =
      DateTime.tryParse(nextKey ?? '')?.toUtc() ??
      last.add(Duration(days: interval.round()));
  return FsrsCard(
    state: FsrsState.review,
    step: null,
    stability: estabilidade.toDouble(),
    difficulty: dificuldade.toDouble(),
    due: due,
    lastReview: last,
  );
}

Map<String, dynamic> _reviewFsrs(
  Map card,
  String quality,
  SrsConfig cfg,
  DateTime agora,
  bool fuzz,
) {
  final srs = {...initSrs(), ..._srsDoCard(card)};
  final antes = fsrsDoCard(card, config: cfg, agora: agora);
  final rating = FsrsRating.fromQuality(quality);
  final depois = cfg.scheduler(fuzz: fuzz).review(antes, rating, agora);

  srs['reviews'] =
      ((srs['reviews'] is num) ? (srs['reviews'] as num).toInt() : 0) + 1;
  if (rating == FsrsRating.again && antes.state == FsrsState.review) {
    srs['lapses'] =
        ((srs['lapses'] is num) ? (srs['lapses'] as num).toInt() : 0) + 1;
  }
  srs['lastReview'] = agora.toIso8601String();
  srs['status'] = depois.state == FsrsState.review ? 'review' : 'learning';
  final dueLocal = depois.due.toLocal();
  final diasAteDue = DateTime(dueLocal.year, dueLocal.month, dueLocal.day)
      .difference(
        DateTime(
          agora.toLocal().year,
          agora.toLocal().month,
          agora.toLocal().day,
        ),
      )
      .inDays;
  srs['interval'] = diasAteDue < 0 ? 0 : diasAteDue;
  srs['nextReview'] = _hojeKey(dueLocal);
  srs['fsrs'] = depois.toJson();
  srs['algoritmo'] = AlgoritmoSrs.fsrs.id;
  return srs;
}

/// Rótulo curto do próximo intervalo previsto para um botão de resposta
/// (sem fuzz, para não "pular" na tela). Ex.: "10 min", "3 dias".
String previsaoIntervalo(
  Map card,
  String quality, {
  AlgoritmoSrs? algoritmo,
  SrsConfig? config,
  DateTime? agora,
}) {
  final now = agora ?? DateTime.now();
  final novo = reviewSrs(
    card,
    quality,
    algoritmo: algoritmo,
    config: config,
    agora: now,
    fuzz: false,
  );
  final fsrs = FsrsCard.fromJson(novo['fsrs']);
  if (fsrs != null && novo['algoritmo'] == AlgoritmoSrs.fsrs.id) {
    final minutos = fsrs.due.difference(now.toUtc()).inMinutes;
    if (minutos < 60 * 24) {
      if (minutos < 60) return '${minutos < 1 ? 1 : minutos} min';
      return '${(minutos / 60).round()} h';
    }
    return formatarIntervalo(fsrs.due.difference(now.toUtc()).inDays);
  }
  final ivl = novo['interval'];
  return formatarIntervalo(ivl is num ? ivl : 0);
}

/// Mapeia as respostas do app para a nota 1–4 (padrão FSRS/Anki).
int ratingDeQualidade(String quality) => FsrsRating.fromQuality(quality).value;

Map<String, dynamic> _reviewSm2(Map card, String quality) {
  final srs = {...initSrs(), ..._srsDoCard(card)};
  final interval = (srs['interval'] is num)
      ? (srs['interval'] as num).toDouble()
      : 0.0;
  final ease = (srs['ease'] is num) ? (srs['ease'] as num).toDouble() : 2.5;

  srs['reviews'] =
      ((srs['reviews'] is num) ? (srs['reviews'] as num).toInt() : 0) + 1;
  srs['lastReview'] = DateTime.now().toIso8601String();

  if (quality == 'again') {
    srs['status'] = 'learning';
    srs['lapses'] =
        ((srs['lapses'] is num) ? (srs['lapses'] as num).toInt() : 0) + 1;
    srs['ease'] = (ease - 0.2).clamp(1.3, double.infinity);
    srs['interval'] = 0;
    srs['nextReview'] = _hojeKey();
  } else if (quality == 'hard') {
    srs['status'] = 'review';
    srs['ease'] = (ease - 0.15).clamp(1.3, double.infinity);
    final novoIntervalo = (interval * 1.2).round();
    srs['interval'] = novoIntervalo < 1 ? 1 : novoIntervalo;
    srs['nextReview'] = _addDaysKey(srs['interval'] as int);
  } else if (quality == 'easy') {
    srs['status'] = 'review';
    final novaEase = ease + 0.1;
    srs['ease'] = novaEase;
    final goodInterval = interval < 1
        ? 1
        : (interval < 6 ? 6 : (interval * ease).round().clamp(1, 1 << 30));
    final intervalCalc = interval < 1
        ? 4
        : [
            goodInterval + 1,
            interval.round() + 1,
            (interval * novaEase * 1.3).round(),
          ].reduce((a, b) => a > b ? a : b);
    srs['interval'] = intervalCalc;
    srs['nextReview'] = _addDaysKey(intervalCalc);
  } else {
    // 'good' (ou qualquer outro valor, mesmo fallback do desktop)
    srs['status'] = 'review';
    final intervalCalc = interval < 1
        ? 1
        : (interval < 6 ? 6 : (interval * ease).round().clamp(1, 1 << 30));
    srs['interval'] = intervalCalc;
    srs['nextReview'] = _addDaysKey(intervalCalc);
  }

  srs['algoritmo'] = AlgoritmoSrs.sm2.id;
  return srs;
}

/// Texto legível pro intervalo em dias (ex.: "3 dias", "1 mês").
String formatarIntervalo(num dias) {
  if (dias <= 0) return 'hoje';
  if (dias == 1) return '1 dia';
  if (dias < 30) return '${dias.round()} dias';
  final meses = (dias / 30).round();
  if (meses == 1) return '1 mês';
  if (meses < 12) return '$meses meses';
  final anos = (dias / 365).round();
  return anos == 1 ? '1 ano' : '$anos anos';
}

/// Estatísticas agregadas — mesmo cálculo de calcStats()/calcStreak() do
/// desktop: total de cards, pendentes, novos hoje, revisados hoje,
/// % de acerto hoje e streak (dias seguidos com pelo menos 1 revisão).
class FlashcardStats {
  final int totalCards;
  final int totalDecks;
  final int due;
  final int newToday;
  final int reviewedToday;
  final int? pctToday;
  final int streak;

  FlashcardStats({
    required this.totalCards,
    required this.totalDecks,
    required this.due,
    required this.newToday,
    required this.reviewedToday,
    required this.pctToday,
    required this.streak,
  });
}

FlashcardStats calcStats(List<Map> cards, List<Map> decks, List<Map> log) {
  final hojeKey = _hojeKey();
  final due = cards.where(isDue).length;
  final newToday = cards
      .where((c) => (c['createdAt']?.toString() ?? '').startsWith(hojeKey))
      .length;
  final logHoje = log.where((item) => item['data'] == hojeKey).toList();
  final certosHoje = logHoje.where((item) => item['correct'] == true).length;
  final pctHoje = logHoje.isNotEmpty
      ? ((certosHoje / logHoje.length) * 100).round()
      : null;

  return FlashcardStats(
    totalCards: cards.length,
    totalDecks: decks.length,
    due: due,
    newToday: newToday,
    reviewedToday: logHoje.length,
    pctToday: pctHoje,
    streak: calcStreak(log),
  );
}

int calcStreak(List<Map> log) {
  final datasComRevisao = <String>{};
  for (final item in log) {
    final data = item['data'];
    if (data != null) datasComRevisao.add(data.toString());
  }
  int count = 0;
  final hoje = DateTime.now();
  for (int i = 0; i < 365; i++) {
    final dia = hoje.subtract(Duration(days: i));
    final key = _hojeKey(dia);
    if (datasComRevisao.contains(key)) {
      count += 1;
    } else if (i > 0) {
      break;
    } else {
      break;
    }
  }
  return count;
}

/// Remove tags HTML e entidades básicas — os fronts/backs dos cards são
/// salvos como HTML (editor rico do desktop); no celular exibimos como
/// texto simples.
String htmlParaTexto(String? html) {
  if (html == null || html.isEmpty) return '';
  var texto = html
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</p>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]*>'), '');
  texto = texto
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'");
  return texto.trim();
}

/// Um card "tem conteúdo" se, tirando as tags HTML, sobra algum texto.
bool htmlTemConteudo(String? html) => htmlParaTexto(html).isNotEmpty;

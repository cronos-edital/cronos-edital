/// Porte fiel do núcleo de flashcards.js (desktop) para Dart: mesmo
/// algoritmo de repetição espaçada (SM-2-like), mesmas métricas.
/// Qualquer mudança na fórmula do desktop deve ser replicada aqui também,
/// para as duas plataformas continuarem calculando o mesmo resultado.
library;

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
/// srs atual do card e devolve o novo srs — cópia exata da fórmula usada
/// no desktop (reviewSrs em flashcards.js).
Map<String, dynamic> reviewSrs(Map card, String quality) {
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

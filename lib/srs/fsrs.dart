/// FSRS-6 (Free Spaced Repetition Scheduler) em Dart puro.
///
/// Porte fiel do agendador de referência `py-fsrs` 6.x
/// (https://github.com/open-spaced-repetition/py-fsrs, licença MIT,
/// Copyright (c) open-spaced-repetition). A mesma fórmula roda no Android,
/// na web/PWA e no desktop (Linux/Windows/macOS), porque todas as
/// plataformas compilam este arquivo — não há uma segunda implementação.
///
/// Sem `dart:io`, sem dependências: seguro para o build web.
library;

import 'dart:math' as math;

/// Notas do FSRS (1–4), na mesma ordem dos botões do app.
enum FsrsRating {
  again(1),
  hard(2),
  good(3),
  easy(4);

  const FsrsRating(this.value);
  final int value;

  static FsrsRating fromValue(int value) =>
      FsrsRating.values.firstWhere((r) => r.value == value);

  /// Converte as respostas do app ('again' | 'hard' | 'good' | 'easy').
  static FsrsRating fromQuality(String quality) {
    switch (quality) {
      case 'again':
        return FsrsRating.again;
      case 'hard':
        return FsrsRating.hard;
      case 'easy':
        return FsrsRating.easy;
      default:
        return FsrsRating.good;
    }
  }
}

enum FsrsState {
  learning(1),
  review(2),
  relearning(3);

  const FsrsState(this.value);
  final int value;

  static FsrsState fromValue(int value) =>
      FsrsState.values.firstWhere((s) => s.value == value);
}

const double fsrsDefaultDecay = 0.1542;

/// Parâmetros padrão do FSRS-6 (21 pesos).
const List<double> fsrsDefaultParameters = [
  0.212,
  1.2931,
  2.3065,
  8.2956,
  6.4133,
  0.8334,
  3.0194,
  0.001,
  1.8722,
  0.1666,
  0.796,
  1.4835,
  0.0614,
  0.2629,
  1.6483,
  0.6014,
  1.8729,
  0.5425,
  0.0912,
  0.0658,
  fsrsDefaultDecay,
];

const double fsrsStabilityMin = 0.001;
const double fsrsMinDifficulty = 1.0;
const double fsrsMaxDifficulty = 10.0;

const List<double> fsrsLowerBounds = [
  fsrsStabilityMin,
  fsrsStabilityMin,
  fsrsStabilityMin,
  fsrsStabilityMin,
  1.0,
  0.001,
  0.001,
  0.001,
  0.0,
  0.0,
  0.001,
  0.001,
  0.001,
  0.001,
  0.0,
  0.0,
  1.0,
  0.0,
  0.0,
  0.0,
  0.1,
];

const List<double> fsrsUpperBounds = [
  100.0,
  100.0,
  100.0,
  100.0,
  10.0,
  4.0,
  4.0,
  0.75,
  4.5,
  0.8,
  3.5,
  5.0,
  0.25,
  0.9,
  4.0,
  1.0,
  6.0,
  2.0,
  2.0,
  0.8,
  0.8,
];

/// Estado de memória de um card no FSRS.
class FsrsCard {
  const FsrsCard({
    this.state = FsrsState.learning,
    this.step = 0,
    this.stability,
    this.difficulty,
    required this.due,
    this.lastReview,
  });

  final FsrsState state;

  /// Passo atual de (re)aprendizado; `null` em revisão.
  final int? step;
  final double? stability;
  final double? difficulty;
  final DateTime due;
  final DateTime? lastReview;

  /// Card novo, devido imediatamente.
  factory FsrsCard.novo([DateTime? agora]) =>
      FsrsCard(due: (agora ?? DateTime.now()).toUtc());

  FsrsCard copyWith({
    FsrsState? state,
    int? step,
    bool clearStep = false,
    double? stability,
    double? difficulty,
    DateTime? due,
    DateTime? lastReview,
  }) {
    return FsrsCard(
      state: state ?? this.state,
      step: clearStep ? null : (step ?? this.step),
      stability: stability ?? this.stability,
      difficulty: difficulty ?? this.difficulty,
      due: due ?? this.due,
      lastReview: lastReview ?? this.lastReview,
    );
  }

  Map<String, dynamic> toJson() => {
    'state': state.value,
    'step': step,
    'stability': stability,
    'difficulty': difficulty,
    'due': due.toUtc().toIso8601String(),
    'lastReview': lastReview?.toUtc().toIso8601String(),
  };

  static FsrsCard? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final due = DateTime.tryParse(raw['due']?.toString() ?? '');
    if (due == null) return null;
    final stateValue = raw['state'];
    final state = stateValue is num && stateValue >= 1 && stateValue <= 3
        ? FsrsState.fromValue(stateValue.toInt())
        : FsrsState.learning;
    final stability = raw['stability'];
    final difficulty = raw['difficulty'];
    final step = raw['step'];
    return FsrsCard(
      state: state,
      step: step is num ? step.toInt() : null,
      stability: stability is num ? stability.toDouble() : null,
      difficulty: difficulty is num ? difficulty.toDouble() : null,
      due: due.toUtc(),
      lastReview: DateTime.tryParse(
        raw['lastReview']?.toString() ?? '',
      )?.toUtc(),
    );
  }
}

/// Configuração do agendador (equivalente ao `Scheduler` do py-fsrs).
class FsrsScheduler {
  FsrsScheduler({
    List<double> parameters = fsrsDefaultParameters,
    this.desiredRetention = 0.9,
    this.learningSteps = const [Duration(minutes: 1), Duration(minutes: 10)],
    this.relearningSteps = const [Duration(minutes: 10)],
    this.maximumInterval = 36500,
    this.enableFuzzing = true,
    math.Random? random,
  }) : parameters = List.unmodifiable(validarParametros(parameters)),
       _random = random ?? math.Random() {
    if (desiredRetention <= 0 || desiredRetention >= 1) {
      throw ArgumentError.value(
        desiredRetention,
        'desiredRetention',
        'deve estar entre 0 e 1',
      );
    }
    if (maximumInterval < 1) {
      throw ArgumentError.value(maximumInterval, 'maximumInterval');
    }
    _decay = -this.parameters[20];
    _factor = math.pow(0.9, 1 / _decay) - 1;
  }

  final List<double> parameters;
  final double desiredRetention;
  final List<Duration> learningSteps;
  final List<Duration> relearningSteps;
  final int maximumInterval;
  final bool enableFuzzing;
  final math.Random _random;
  late final double _decay;
  late final double _factor;

  static List<double> validarParametros(List<double> parameters) {
    if (parameters.length != fsrsLowerBounds.length) {
      throw ArgumentError(
        'Esperados ${fsrsLowerBounds.length} parâmetros, '
        'recebidos ${parameters.length}.',
      );
    }
    final erros = <String>[];
    for (var i = 0; i < parameters.length; i++) {
      final p = parameters[i];
      if (p.isNaN || p < fsrsLowerBounds[i] || p > fsrsUpperBounds[i]) {
        erros.add(
          'parameters[$i] = $p fora de '
          '(${fsrsLowerBounds[i]}, ${fsrsUpperBounds[i]})',
        );
      }
    }
    if (erros.isNotEmpty) throw ArgumentError(erros.join('\n'));
    return parameters;
  }

  /// Probabilidade estimada de lembrar o card em [agora].
  double retrievability(FsrsCard card, [DateTime? agora]) {
    final last = card.lastReview;
    final s = card.stability;
    if (last == null || s == null) return 0;
    final now = (agora ?? DateTime.now()).toUtc();
    final elapsed = math.max(0, _diasInteiros(now.difference(last)));
    return _retrievabilityDias(elapsed.toDouble(), s);
  }

  double _retrievabilityDias(double elapsedDays, double stability) =>
      math.pow(1 + _factor * elapsedDays / stability, _decay).toDouble();

  /// Aplica [rating] em [card] no instante [agora] (UTC).
  FsrsCard review(FsrsCard card, FsrsRating rating, [DateTime? agora]) {
    final now = (agora ?? DateTime.now()).toUtc();
    final last = card.lastReview;
    final int? diasDesdeUltima = last == null
        ? null
        : _diasInteiros(now.difference(last));

    double? s = card.stability;
    double? d = card.difficulty;
    var state = card.state;
    int? step = card.step;
    late Duration next;

    switch (card.state) {
      case FsrsState.learning:
        step ??= 0;
        if (s == null || d == null) {
          s = _initialStability(rating);
          d = _initialDifficulty(rating, clamp: true);
        } else if (diasDesdeUltima != null && diasDesdeUltima < 1) {
          s = _shortTermStability(s, rating);
          d = _nextDifficulty(d, rating);
        } else {
          s = _nextStability(d, s, retrievability(card, now), rating);
          d = _nextDifficulty(d, rating);
        }

        if (learningSteps.isEmpty ||
            (step >= learningSteps.length && rating != FsrsRating.again)) {
          state = FsrsState.review;
          step = null;
          next = Duration(days: _nextInterval(s));
        } else {
          switch (rating) {
            case FsrsRating.again:
              step = 0;
              next = learningSteps[0];
            case FsrsRating.hard:
              if (step == 0 && learningSteps.length == 1) {
                next = learningSteps[0] * 1.5;
              } else if (step == 0 && learningSteps.length >= 2) {
                next = (learningSteps[0] + learningSteps[1]) ~/ 2;
              } else {
                next = learningSteps[step];
              }
            case FsrsRating.good:
              if (step + 1 == learningSteps.length) {
                state = FsrsState.review;
                step = null;
                next = Duration(days: _nextInterval(s));
              } else {
                step += 1;
                next = learningSteps[step];
              }
            case FsrsRating.easy:
              state = FsrsState.review;
              step = null;
              next = Duration(days: _nextInterval(s));
          }
        }
      case FsrsState.review:
        if (s == null || d == null) {
          throw StateError('Card em revisão sem estabilidade/dificuldade.');
        }
        if (diasDesdeUltima != null && diasDesdeUltima < 1) {
          s = _shortTermStability(s, rating);
        } else {
          s = _nextStability(d, s, retrievability(card, now), rating);
        }
        d = _nextDifficulty(d, rating);

        if (rating == FsrsRating.again) {
          if (relearningSteps.isEmpty) {
            next = Duration(days: _nextInterval(s));
          } else {
            state = FsrsState.relearning;
            step = 0;
            next = relearningSteps[0];
          }
        } else {
          next = Duration(days: _nextInterval(s));
        }
      case FsrsState.relearning:
        if (s == null || d == null) {
          throw StateError('Card em reaprendizado sem estado de memória.');
        }
        step ??= 0;
        if (diasDesdeUltima != null && diasDesdeUltima < 1) {
          s = _shortTermStability(s, rating);
          d = _nextDifficulty(d, rating);
        } else {
          s = _nextStability(d, s, retrievability(card, now), rating);
          d = _nextDifficulty(d, rating);
        }

        if (relearningSteps.isEmpty ||
            (step >= relearningSteps.length && rating != FsrsRating.again)) {
          state = FsrsState.review;
          step = null;
          next = Duration(days: _nextInterval(s));
        } else {
          switch (rating) {
            case FsrsRating.again:
              step = 0;
              next = relearningSteps[0];
            case FsrsRating.hard:
              if (step == 0 && relearningSteps.length == 1) {
                next = relearningSteps[0] * 1.5;
              } else if (step == 0 && relearningSteps.length >= 2) {
                next = (relearningSteps[0] + relearningSteps[1]) ~/ 2;
              } else {
                next = relearningSteps[step];
              }
            case FsrsRating.good:
              if (step + 1 == relearningSteps.length) {
                state = FsrsState.review;
                step = null;
                next = Duration(days: _nextInterval(s));
              } else {
                step += 1;
                next = relearningSteps[step];
              }
            case FsrsRating.easy:
              state = FsrsState.review;
              step = null;
              next = Duration(days: _nextInterval(s));
          }
        }
    }

    if (enableFuzzing && state == FsrsState.review) {
      next = _fuzz(next);
    }

    return FsrsCard(
      state: state,
      step: step,
      stability: s,
      difficulty: d,
      due: now.add(next),
      lastReview: now,
    );
  }

  /// Reconstrói o estado do card repetindo o histórico de notas.
  FsrsCard reschedule(
    Iterable<({FsrsRating rating, DateTime when})> historico, {
    DateTime? criadoEm,
  }) {
    final ordenado = historico.toList()
      ..sort((a, b) => a.when.compareTo(b.when));
    var card = FsrsCard.novo(
      criadoEm ?? (ordenado.isEmpty ? null : ordenado.first.when),
    );
    final semFuzz = copyWith(enableFuzzing: false);
    for (final item in ordenado) {
      card = semFuzz.review(card, item.rating, item.when);
    }
    return card;
  }

  FsrsScheduler copyWith({
    List<double>? parameters,
    double? desiredRetention,
    int? maximumInterval,
    bool? enableFuzzing,
  }) {
    return FsrsScheduler(
      parameters: parameters ?? this.parameters,
      desiredRetention: desiredRetention ?? this.desiredRetention,
      learningSteps: learningSteps,
      relearningSteps: relearningSteps,
      maximumInterval: maximumInterval ?? this.maximumInterval,
      enableFuzzing: enableFuzzing ?? this.enableFuzzing,
      random: _random,
    );
  }

  // ---- fórmulas (mesmos nomes do py-fsrs) ----

  static int _diasInteiros(Duration d) {
    // timedelta.days do Python arredonda para baixo (floor), inclusive
    // para valores negativos.
    final micros = d.inMicroseconds;
    const microsPorDia = Duration.microsecondsPerDay;
    return (micros / microsPorDia).floor();
  }

  double _clampDifficulty(double d) =>
      d.clamp(fsrsMinDifficulty, fsrsMaxDifficulty).toDouble();

  double _clampStability(double s) => math.max(s, fsrsStabilityMin);

  double _initialStability(FsrsRating rating) =>
      _clampStability(parameters[rating.value - 1]);

  double _initialDifficulty(FsrsRating rating, {required bool clamp}) {
    final d =
        parameters[4] -
        math.pow(math.e, parameters[5] * (rating.value - 1)) +
        1;
    return clamp ? _clampDifficulty(d.toDouble()) : d.toDouble();
  }

  int _nextInterval(double stability) {
    final raw =
        (stability / _factor) *
        (math.pow(desiredRetention, 1 / _decay).toDouble() - 1);
    var ivl = _pythonRound(raw);
    ivl = math.max(ivl, 1);
    ivl = math.min(ivl, maximumInterval);
    return ivl;
  }

  /// Intervalo contínuo (sem arredondar) para uma estabilidade.
  double predizerIntervaloContinuo(double stability) =>
      (stability / _factor) *
      (math.pow(desiredRetention, 1 / _decay).toDouble() - 1);

  /// Intervalo (em dias) que o agendador daria para uma estabilidade.
  int intervaloParaEstabilidade(double stability) => _nextInterval(stability);

  double _shortTermStability(double stability, FsrsRating rating) {
    var inc =
        math.pow(math.e, parameters[17] * (rating.value - 3 + parameters[18])) *
        math.pow(stability, -parameters[19]);
    if (rating != FsrsRating.again) inc = math.max(inc, 1.0);
    return _clampStability(stability * inc);
  }

  double _nextDifficulty(double difficulty, FsrsRating rating) {
    final arg1 = _initialDifficulty(FsrsRating.easy, clamp: false);
    final delta = -(parameters[6] * (rating.value - 3));
    final arg2 = difficulty + (10.0 - difficulty) * delta / 9.0;
    final next = parameters[7] * arg1 + (1 - parameters[7]) * arg2;
    return _clampDifficulty(next);
  }

  double _nextStability(
    double difficulty,
    double stability,
    double r,
    FsrsRating rating,
  ) {
    final double next;
    if (rating == FsrsRating.again) {
      final longo =
          parameters[11] *
          math.pow(difficulty, -parameters[12]) *
          (math.pow(stability + 1, parameters[13]) - 1) *
          math.pow(math.e, (1 - r) * parameters[14]);
      final curto =
          stability / math.pow(math.e, parameters[17] * parameters[18]);
      next = math.min(longo.toDouble(), curto.toDouble());
    } else {
      final hardPenalty = rating == FsrsRating.hard ? parameters[15] : 1.0;
      final easyBonus = rating == FsrsRating.easy ? parameters[16] : 1.0;
      next =
          stability *
          (1 +
              math.pow(math.e, parameters[8]) *
                  (11 - difficulty) *
                  math.pow(stability, -parameters[9]) *
                  (math.pow(math.e, (1 - r) * parameters[10]) - 1) *
                  hardPenalty *
                  easyBonus);
    }
    return _clampStability(next);
  }

  Duration _fuzz(Duration interval) {
    final dias = interval.inDays;
    if (dias < 2.5) return interval;
    var delta = 1.0;
    const faixas = [
      (2.5, 7.0, 0.15),
      (7.0, 20.0, 0.1),
      (20.0, double.infinity, 0.05),
    ];
    for (final (inicio, fim, fator) in faixas) {
      delta += fator * math.max(math.min(dias.toDouble(), fim) - inicio, 0.0);
    }
    var minIvl = _pythonRound(dias - delta);
    var maxIvl = _pythonRound(dias + delta);
    minIvl = math.max(2, minIvl);
    maxIvl = math.min(maxIvl, maximumInterval);
    minIvl = math.min(minIvl, maxIvl);
    final sorteado = (_random.nextDouble() * (maxIvl - minIvl + 1)) + minIvl;
    return Duration(days: math.min(sorteado.floor(), maximumInterval));
  }

  /// `round()` do Python 3: arredondamento bancário (metade para o par).
  static int _pythonRound(double x) {
    final piso = x.floorToDouble();
    final diff = x - piso;
    if (diff > 0.5) return piso.toInt() + 1;
    if (diff < 0.5) return piso.toInt();
    return piso.toInt().isEven ? piso.toInt() : piso.toInt() + 1;
  }

  /// Probabilidade de lembrar após [elapsedDays] com estabilidade [s].
  /// Exposto para o otimizador e para estatísticas.
  double predizerRetencao(double elapsedDays, double s) =>
      _retrievabilityDias(elapsedDays, s);
}

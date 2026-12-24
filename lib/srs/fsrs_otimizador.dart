import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'fsrs.dart';
import 'revlog.dart';

/// Resultado de uma rodada do otimizador de parâmetros FSRS.
class ResultadoOtimizacao {
  const ResultadoOtimizacao({
    required this.parametros,
    required this.logLossAntes,
    required this.logLossDepois,
    required this.rmseAntes,
    required this.rmseDepois,
    required this.amostras,
    required this.aplicavel,
    this.motivo,
  });

  final List<double> parametros;
  final double logLossAntes;
  final double logLossDepois;
  final double rmseAntes;
  final double rmseDepois;

  /// Quantas revisões entraram no cálculo da perda.
  final int amostras;

  /// `true` quando os novos parâmetros melhoram a métrica e podem ser
  /// aplicados. Caso contrário, [motivo] explica.
  final bool aplicavel;
  final String? motivo;
}

/// Otimizador local dos 21 pesos do FSRS a partir do log de revisões.
///
/// Implementação mínima e sem dependências: replay das revisões de cada
/// card com os pesos candidatos, perda log-loss (entropia cruzada binária)
/// entre a retenção prevista e o resultado real (acertou = nota > 1) nas
/// revisões feitas pelo menos 1 dia depois da anterior, gradiente por
/// diferenças finitas e Adam. Roda offline; em plataformas nativas vai
/// para um isolate (`compute`), na web cede o event loop entre passos.
class FsrsOtimizador {
  FsrsOtimizador({
    this.iteracoes = 60,
    this.taxaAprendizado = 0.04,
    this.regularizacao = 0.02,
    this.minimoRevisoes = 400,
    this.minimoAmostras = 50,
  });

  final int iteracoes;
  final double taxaAprendizado;
  final double regularizacao;
  final int minimoRevisoes;
  final int minimoAmostras;

  /// Sequências (rating, instante) por card, prontas para o replay.
  static List<List<(int, int)>> prepararSequencias(
    Map<String, List<RevlogEntrada>> porCard,
  ) {
    return [
      for (final lista in porCard.values)
        if (lista.length >= 2)
          [
            for (final e in lista)
              (e.rating, e.quando.toUtc().millisecondsSinceEpoch),
          ],
    ];
  }

  Future<ResultadoOtimizacao> otimizar(
    Map<String, List<RevlogEntrada>> porCard, {
    List<double> inicial = fsrsDefaultParameters,
  }) async {
    final totalRevisoes = porCard.values.fold<int>(0, (a, l) => a + l.length);
    final seqs = prepararSequencias(porCard);
    if (totalRevisoes < minimoRevisoes) {
      final m = _avaliar(seqs, inicial);
      return ResultadoOtimizacao(
        parametros: inicial,
        logLossAntes: m.$1,
        logLossDepois: m.$1,
        rmseAntes: m.$2,
        rmseDepois: m.$2,
        amostras: m.$3,
        aplicavel: false,
        motivo:
            'São necessárias pelo menos $minimoRevisoes revisões '
            '(há $totalRevisoes).',
      );
    }
    final args = _ArgsOtimizacao(
      seqs,
      List<double>.from(inicial),
      iteracoes,
      taxaAprendizado,
      regularizacao,
      minimoAmostras,
    );
    if (kIsWeb) return _otimizarCooperativo(args);
    return compute(_otimizarSync, args);
  }

  Future<ResultadoOtimizacao> _otimizarCooperativo(_ArgsOtimizacao a) async {
    final estado = _EstadoAdam(a);
    while (!estado.terminou) {
      estado.passo();
      await Future<void>.delayed(Duration.zero);
    }
    return estado.resultado();
  }
}

class _ArgsOtimizacao {
  const _ArgsOtimizacao(
    this.seqs,
    this.inicial,
    this.iteracoes,
    this.lr,
    this.reg,
    this.minimoAmostras,
  );
  final List<List<(int, int)>> seqs;
  final List<double> inicial;
  final int iteracoes;
  final double lr;
  final double reg;
  final int minimoAmostras;
}

ResultadoOtimizacao _otimizarSync(_ArgsOtimizacao a) {
  final estado = _EstadoAdam(a);
  while (!estado.terminou) {
    estado.passo();
  }
  return estado.resultado();
}

class _EstadoAdam {
  _EstadoAdam(this.a)
    : p = List<double>.from(a.inicial),
      m = List<double>.filled(21, 0),
      v = List<double>.filled(21, 0) {
    final base = _avaliar(a.seqs, a.inicial);
    lossAntes = base.$1;
    rmseAntes = base.$2;
    amostras = base.$3;
    melhor = List<double>.from(p);
    melhorLoss = lossAntes;
  }

  final _ArgsOtimizacao a;
  final List<double> p;
  final List<double> m;
  final List<double> v;
  late final double lossAntes;
  late final double rmseAntes;
  late final int amostras;
  late List<double> melhor;
  late double melhorLoss;
  int t = 0;

  bool get terminou => t >= a.iteracoes || amostras < a.minimoAmostras;

  double _objetivo(List<double> params) {
    var penal = 0.0;
    for (var i = 0; i < 21; i++) {
      final escala = fsrsUpperBounds[i] - fsrsLowerBounds[i];
      final d = (params[i] - fsrsDefaultParameters[i]) / escala;
      penal += d * d;
    }
    return _avaliar(a.seqs, params).$1 + a.reg * penal;
  }

  void passo() {
    t++;
    final f0 = _objetivo(p);
    final grad = List<double>.filled(21, 0);
    for (var i = 0; i < 21; i++) {
      final escala = fsrsUpperBounds[i] - fsrsLowerBounds[i];
      final h = 1e-4 * escala;
      final q = List<double>.from(p);
      q[i] = (q[i] + h).clamp(fsrsLowerBounds[i], fsrsUpperBounds[i]);
      final passoReal = q[i] - p[i];
      if (passoReal == 0) {
        q[i] = (p[i] - h).clamp(fsrsLowerBounds[i], fsrsUpperBounds[i]);
        final pr = q[i] - p[i];
        if (pr == 0) continue;
        grad[i] = (_objetivo(q) - f0) / pr;
      } else {
        grad[i] = (_objetivo(q) - f0) / passoReal;
      }
    }
    const b1 = 0.9, b2 = 0.999, eps = 1e-8;
    for (var i = 0; i < 21; i++) {
      // Gradiente no espaço normalizado (cada peso em [0,1]).
      final escala = fsrsUpperBounds[i] - fsrsLowerBounds[i];
      final g = grad[i] * escala;
      m[i] = b1 * m[i] + (1 - b1) * g;
      v[i] = b2 * v[i] + (1 - b2) * g * g;
      final mh = m[i] / (1 - math.pow(b1, t));
      final vh = v[i] / (1 - math.pow(b2, t));
      final delta = a.lr * mh / (math.sqrt(vh) + eps);
      p[i] = (p[i] - delta * escala)
          .clamp(fsrsLowerBounds[i], fsrsUpperBounds[i])
          .toDouble();
    }
    final f = _avaliar(a.seqs, p).$1;
    if (f < melhorLoss) {
      melhorLoss = f;
      melhor = List<double>.from(p);
    }
  }

  ResultadoOtimizacao resultado() {
    if (amostras < a.minimoAmostras) {
      return ResultadoOtimizacao(
        parametros: a.inicial,
        logLossAntes: lossAntes,
        logLossDepois: lossAntes,
        rmseAntes: rmseAntes,
        rmseDepois: rmseAntes,
        amostras: amostras,
        aplicavel: false,
        motivo:
            'Poucas revisões com pelo menos 1 dia de intervalo '
            '($amostras; mínimo ${a.minimoAmostras}).',
      );
    }
    final depois = _avaliar(a.seqs, melhor);
    final melhorou = depois.$1 < lossAntes - 1e-6;
    return ResultadoOtimizacao(
      parametros: melhorou ? melhor : a.inicial,
      logLossAntes: lossAntes,
      logLossDepois: depois.$1,
      rmseAntes: rmseAntes,
      rmseDepois: depois.$2,
      amostras: amostras,
      aplicavel: melhorou,
      motivo: melhorou ? null : 'Os parâmetros atuais já são os melhores.',
    );
  }
}

/// (logLoss médio, RMSE, amostras) para um conjunto de pesos.
(double, double, int) _avaliar(
  List<List<(int, int)>> seqs,
  List<double> params,
) {
  final sched = FsrsScheduler(parameters: params, enableFuzzing: false);
  var loss = 0.0;
  var sq = 0.0;
  var n = 0;
  const msDia = 86400000;
  for (final seq in seqs) {
    var card = FsrsCard.novo(
      DateTime.fromMillisecondsSinceEpoch(seq.first.$2, isUtc: true),
    );
    for (final (rating, ms) in seq) {
      final quando = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
      final last = card.lastReview;
      final s = card.stability;
      if (last != null && s != null) {
        final dias = ((ms - last.millisecondsSinceEpoch) / msDia).floor();
        if (dias >= 1) {
          final r = sched
              .predizerRetencao(dias.toDouble(), s)
              .clamp(1e-4, 1 - 1e-4);
          final y = rating > 1 ? 1.0 : 0.0;
          loss += -(y * math.log(r) + (1 - y) * math.log(1 - r));
          sq += (r - y) * (r - y);
          n++;
        }
      }
      card = sched.review(card, FsrsRating.fromValue(rating), quando);
    }
  }
  if (n == 0) return (0, 0, 0);
  return (loss / n, math.sqrt(sq / n), n);
}

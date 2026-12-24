import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/flashcards_srs.dart' as srs;
import 'package:tracker_editais/srs/fsrs.dart';
import 'package:tracker_editais/srs/fsrs_otimizador.dart';
import 'package:tracker_editais/srs/revlog.dart';
import 'package:tracker_editais/srs/srs_config.dart';

Map<String, dynamic> _cardNovo([String id = 'c1']) => {
  'id': id,
  'deckId': 'd1',
  'srs': srs.initSrs(),
};

void main() {
  const fsrsCfg = SrsConfig(algoritmo: AlgoritmoSrs.fsrs);
  const sm2Cfg = SrsConfig(algoritmo: AlgoritmoSrs.sm2);

  group('reviewSrs com FSRS (#73)', () {
    test('card novo + Bom fica em aprendizado, devido hoje', () {
      final agora = DateTime(2026, 5, 10, 9);
      final novo = srs.reviewSrs(
        _cardNovo(),
        'good',
        config: fsrsCfg,
        agora: agora,
        fuzz: false,
      );
      expect(novo['status'], 'learning');
      expect(novo['algoritmo'], 'fsrs');
      expect(novo['nextReview'], '2026-05-10');
      expect(novo['reviews'], 1);
      expect(novo['ease'], 2.5, reason: 'campo do SM-2 é preservado');
      final f = FsrsCard.fromJson(novo['fsrs'])!;
      expect(f.state, FsrsState.learning);
      expect(f.stability, closeTo(2.3065, 1e-9));
    });

    test('Fácil leva direto para revisão com intervalo em dias', () {
      final agora = DateTime.now();
      final novo = srs.reviewSrs(
        _cardNovo(),
        'easy',
        config: fsrsCfg,
        agora: agora,
        fuzz: false,
      );
      expect(novo['status'], 'review');
      expect(novo['interval'], greaterThanOrEqualTo(1));
      expect(srs.isDue({'srs': novo}), isFalse);
    });

    test('lapso conta só quando o card estava em revisão', () {
      final t0 = DateTime(2026, 5, 10, 9);
      var card = _cardNovo();
      card['srs'] = srs.reviewSrs(
        card,
        'easy',
        config: fsrsCfg,
        agora: t0,
        fuzz: false,
      );
      card['srs'] = srs.reviewSrs(
        card,
        'again',
        config: fsrsCfg,
        agora: t0.add(const Duration(days: 9)),
        fuzz: false,
      );
      expect(card['srs']['lapses'], 1);
      expect(card['srs']['status'], 'learning');
    });

    test('trocar de algoritmo não perde dados (FSRS -> SM-2 -> FSRS)', () {
      final t0 = DateTime(2026, 5, 10, 9);
      final card = _cardNovo();
      card['srs'] = srs.reviewSrs(
        card,
        'easy',
        config: fsrsCfg,
        agora: t0,
        fuzz: false,
      );
      final estadoFsrs = card['srs']['fsrs'];
      card['srs'] = srs.reviewSrs(card, 'good', config: sm2Cfg);
      expect(card['srs']['algoritmo'], 'sm2');
      expect(card['srs']['fsrs'], estadoFsrs, reason: 'SM-2 não apaga o FSRS');
      expect(card['srs']['ease'], isA<num>());
    });

    test('override por baralho', () {
      expect(
        fsrsCfg.algoritmoParaDeck({'srsAlgoritmo': 'sm2'}),
        AlgoritmoSrs.sm2,
      );
      expect(
        sm2Cfg.algoritmoParaDeck({'srsAlgoritmo': 'fsrs'}),
        AlgoritmoSrs.fsrs,
      );
      expect(sm2Cfg.algoritmoParaDeck({}), AlgoritmoSrs.sm2);
      expect(sm2Cfg.algoritmoParaDeck(null), AlgoritmoSrs.sm2);
    });

    test('previsão de intervalo mostra minutos no aprendizado', () {
      final agora = DateTime(2026, 5, 10, 9);
      expect(
        srs.previsaoIntervalo(
          _cardNovo(),
          'again',
          config: fsrsCfg,
          agora: agora,
        ),
        '1 min',
      );
      expect(
        srs.previsaoIntervalo(
          _cardNovo(),
          'good',
          config: fsrsCfg,
          agora: agora,
        ),
        '10 min',
      );
      expect(
        srs.previsaoIntervalo(
          _cardNovo(),
          'easy',
          config: fsrsCfg,
          agora: agora,
        ),
        endsWith('dias'),
      );
    });

    test('conversão SM-2 -> FSRS respeita o intervalo atual', () {
      final s = {
        'status': 'review',
        'ease': 2.5,
        'interval': 20,
        'lastReview': '2026-05-01T10:00:00.000',
        'nextReview': '2026-05-21',
      };
      final f = srs.estadoFsrsInicialDeSm2(s, config: fsrsCfg);
      expect(f.state, FsrsState.review);
      final ivl = fsrsCfg
          .scheduler(fuzz: false)
          .intervaloParaEstabilidade(f.stability!);
      expect(ivl, 20);
      expect(f.difficulty, closeTo(5.0, 1e-9));
      expect(
        srs.estadoFsrsInicialDeSm2(srs.initSrs()).state,
        FsrsState.learning,
      );
    });
  });

  group('SrsConfig', () {
    test('JSON inválido cai no padrão campo a campo', () {
      final c = SrsConfig.fromJson({
        'algoritmo': 'xyz',
        'retencaoDesejada': 5,
        'intervaloMaximo': -3,
        'parametros': [1, 2],
      });
      expect(c.algoritmo, AlgoritmoSrs.sm2);
      expect(c.retencaoDesejada, SrsConfig.retencaoMaxima);
      expect(c.intervaloMaximo, 1);
      expect(c.parametros, isNull);
      expect(SrsConfig.fromJson('lixo'), const SrsConfig());
    });

    test('ida e volta JSON', () {
      final c = SrsConfig(
        algoritmo: AlgoritmoSrs.fsrs,
        retencaoDesejada: 0.85,
        intervaloMaximo: 365,
        parametros: List<double>.from(fsrsDefaultParameters),
        parametrosOtimizadosEm: DateTime(2026, 1, 1),
      );
      expect(SrsConfig.fromJson(c.toJson()), c);
    });
  });

  group('Log de revisões (#74)', () {
    test('entrada completa com rating, estado e duração', () {
      final agora = DateTime(2026, 5, 10, 9);
      final card = _cardNovo();
      final depois = srs.reviewSrs(
        card,
        'hard',
        config: fsrsCfg,
        agora: agora,
        fuzz: false,
      );
      final e = montarEntradaLog(
        concursoId: 'k1',
        cardAntes: card,
        srsDepois: depois,
        quality: 'hard',
        correto: true,
        agora: agora,
        duracaoMs: 4200,
      );
      expect(e['rating'], 2);
      expect(e['algoritmo'], 'fsrs');
      expect(e['estadoAnterior'], 'new');
      expect(e['duracaoMs'], 4200);
      expect(e['stability'], isA<double>());
      expect(e['diasDesdeUltima'], isNull);
      // Campos legados continuam presentes.
      for (final k in [
        'id',
        'cardId',
        'quality',
        'correct',
        'data',
        'createdAt',
      ]) {
        expect(e.containsKey(k), isTrue, reason: k);
      }
    });

    test('entradas legadas (sem rating) são lidas pela qualidade', () {
      final e = RevlogEntrada.fromMap({
        'cardId': 'x',
        'quality': 'again',
        'createdAt': '2026-01-01T10:00:00.000',
      })!;
      expect(e.rating, 1);
      expect(RevlogEntrada.fromMap({'quality': 'good'}), isNull);
    });

    test('retenção real conta só revisões maduras', () {
      final log = [
        {
          'cardId': 'a',
          'rating': 3,
          'estadoAnterior': 'new',
          'createdAt': '2026-05-01T10:00:00',
        },
        {
          'cardId': 'a',
          'rating': 3,
          'estadoAnterior': 'review',
          'createdAt': '2026-05-05T10:00:00',
          'duracaoMs': 2000,
        },
        {
          'cardId': 'a',
          'rating': 1,
          'estadoAnterior': 'review',
          'createdAt': '2026-05-09T10:00:00',
          'duracaoMs': 4000,
        },
        {
          'cardId': 'b',
          'quality': 'good',
          'diasDesdeUltima': 3,
          'createdAt': '2026-05-09T11:00:00',
        },
      ];
      final r = calcularRetencao(
        log,
        desde: DateTime(2026, 5, 1),
        ate: DateTime(2026, 5, 31),
      );
      expect(r.revisoes, 4);
      expect(r.revisoesMaduras, 3);
      expect(r.acertosMaduros, 2);
      expect(r.retencao, closeTo(2 / 3, 1e-9));
      expect(r.tempoMedioMs, 3000);
    });

    test('migração reconstrói pelo histórico e aproxima sem histórico', () {
      final cards = [
        {
          'id': 'a',
          'srs': {'status': 'review', 'interval': 3, 'ease': 2.5},
        },
        {
          'id': 'b',
          'srs': {'status': 'review', 'interval': 10, 'ease': 2.3},
        },
        {'id': 'c', 'srs': srs.initSrs()},
      ];
      final log = [
        {'cardId': 'a', 'quality': 'good', 'createdAt': '2026-05-01T10:00:00Z'},
        {'cardId': 'a', 'quality': 'good', 'createdAt': '2026-05-01T10:10:00Z'},
        {'cardId': 'a', 'quality': 'good', 'createdAt': '2026-05-03T10:10:00Z'},
      ];
      final r = migrarCardsParaFsrs(cards, log, fsrsCfg);
      expect(r.peloHistorico, 1);
      expect(r.aproximados, 1);
      expect(r.cards[0]['srs']['fsrs'], isNotNull);
      expect(r.cards[0]['srs']['ease'], 2.5);
      expect(r.cards[1]['srs']['fsrs'], isNotNull);
      expect(r.cards[2]['srs']['fsrs'], isNull);
      final esperado = fsrsCfg.scheduler(fuzz: false).reschedule([
        (rating: FsrsRating.good, when: DateTime.utc(2026, 5, 1, 10)),
        (rating: FsrsRating.good, when: DateTime.utc(2026, 5, 1, 10, 10)),
        (rating: FsrsRating.good, when: DateTime.utc(2026, 5, 3, 10, 10)),
      ]);
      expect(
        FsrsCard.fromJson(r.cards[0]['srs']['fsrs'])!.stability,
        esperado.stability,
      );
    });

    test('projeção de carga agrupa atrasados em hoje', () {
      final hoje = DateTime(2026, 5, 10);
      final carga = projetarCargaFlashcards(
        [
          {'srs': srs.initSrs()},
          {
            'srs': {'status': 'review', 'nextReview': '2026-05-01'},
          },
          {
            'srs': {'status': 'review', 'nextReview': '2026-05-12'},
          },
          {
            'srs': {'status': 'review', 'nextReview': '2027-01-01'},
          },
          {'suspended': true, 'srs': srs.initSrs()},
        ],
        dias: 7,
        hoje: hoje,
      );
      expect(carga['2026-05-10'], 2);
      expect(carga['2026-05-12'], 1);
      expect(carga.length, 7);
      expect(carga.values.reduce((a, b) => a + b), 3);
    });
  });

  group('Otimizador FSRS (#75)', () {
    Map<String, List<RevlogEntrada>> simular(
      List<double> pesos,
      int cards,
      int seed,
    ) {
      final rnd = math.Random(seed);
      final sched = FsrsScheduler(parameters: pesos, enableFuzzing: false);
      final out = <String, List<RevlogEntrada>>{};
      for (var c = 0; c < cards; c++) {
        var t = DateTime.utc(
          2025,
          1,
          1,
        ).add(Duration(hours: rnd.nextInt(2000)));
        var card = FsrsCard.novo(t);
        final lista = <RevlogEntrada>[];
        for (var i = 0; i < 8; i++) {
          int rating;
          if (card.stability == null) {
            rating = 3;
          } else {
            final dias = t.difference(card.lastReview!).inDays;
            final r = sched.predizerRetencao(dias.toDouble(), card.stability!);
            rating = rnd.nextDouble() < r
                ? (rnd.nextDouble() < 0.15 ? 2 : 3)
                : 1;
          }
          lista.add(RevlogEntrada(cardId: 'c$c', rating: rating, quando: t));
          card = sched.review(card, FsrsRating.fromValue(rating), t);
          // revisa com atraso aleatório (às vezes adiantado)
          final ivl = card.due.difference(t);
          final fator = 0.5 + rnd.nextDouble() * 1.5;
          t = t.add(Duration(minutes: (ivl.inMinutes * fator).round() + 1));
        }
        out['c$c'] = lista;
      }
      return out;
    }

    test('sem revisões suficientes não aplica', () async {
      final r = await FsrsOtimizador().otimizar(
        simular(fsrsDefaultParameters, 10, 1),
      );
      expect(r.aplicavel, isFalse);
      expect(r.motivo, contains('400'));
      expect(r.parametros, fsrsDefaultParameters);
    });

    test('melhora a perda em dados gerados com outros pesos', () async {
      final verdadeiros = [...fsrsDefaultParameters];
      verdadeiros[8] = 1.2; // recall mais difícil que o padrão
      verdadeiros[0] = 0.8;
      verdadeiros[2] = 1.0;
      final dados = simular(verdadeiros, 160, 7);
      final r = await FsrsOtimizador(iteracoes: 25).otimizar(dados);
      expect(r.amostras, greaterThan(400));
      expect(r.aplicavel, isTrue, reason: r.motivo);
      expect(r.logLossDepois, lessThan(r.logLossAntes));
      // Parâmetros continuam válidos para o agendador.
      expect(() => FsrsScheduler(parameters: r.parametros), returnsNormally);
    });
  });
}

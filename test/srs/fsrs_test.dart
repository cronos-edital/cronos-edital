import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/srs/fsrs.dart';

void main() {
  final vetores =
      jsonDecode(File('test/fixtures/fsrs_vectors.json').readAsStringSync())
          as Map<String, dynamic>;

  group('FSRS-6 — paridade com py-fsrs (vetores de referência)', () {
    for (final caso in (vetores['cases'] as List).cast<Map>()) {
      test(caso['name'], () {
        final config = (caso['config'] as Map).cast<String, dynamic>();
        final scheduler = FsrsScheduler(
          enableFuzzing: false,
          desiredRetention:
              (config['desired_retention'] as num?)?.toDouble() ?? 0.9,
          maximumInterval:
              (config['maximum_interval'] as num?)?.toInt() ?? 36500,
        );
        var card = FsrsCard.novo(DateTime.parse(vetores['base'] as String));
        for (final passo in (caso['steps'] as List).cast<Map>()) {
          final quando = DateTime.parse(passo['when'] as String);
          card = scheduler.review(
            card,
            FsrsRating.fromValue(passo['rating'] as int),
            quando,
          );
          expect(card.state.value, passo['state'], reason: '$passo');
          expect(card.step, passo['step'], reason: '$passo');
          expect(
            card.stability,
            closeTo((passo['stability'] as num).toDouble(), 1e-9),
          );
          expect(
            card.difficulty,
            closeTo((passo['difficulty'] as num).toDouble(), 1e-9),
          );
          expect(card.due, DateTime.parse(passo['due'] as String));
          expect(
            scheduler.retrievability(card, card.due),
            closeTo((passo['retrievability_at_due'] as num).toDouble(), 1e-9),
          );
        }
      });
    }
  });

  group('FSRS — regras gerais', () {
    test('parâmetros fora dos limites são rejeitados', () {
      final ruins = [...fsrsDefaultParameters]..[4] = 50;
      expect(() => FsrsScheduler(parameters: ruins), throwsArgumentError);
      expect(
        () => FsrsScheduler(parameters: fsrsDefaultParameters.sublist(1)),
        throwsArgumentError,
      );
    });

    test('retenção desejada maior gera intervalos menores', () {
      final agora = DateTime.utc(2026, 3, 1);
      FsrsCard revisar(double retencao) {
        final s = FsrsScheduler(
          desiredRetention: retencao,
          enableFuzzing: false,
        );
        var c = FsrsCard.novo(agora);
        c = s.review(c, FsrsRating.easy, agora);
        return c;
      }

      final alta = revisar(0.97).due;
      final baixa = revisar(0.80).due;
      expect(alta.isBefore(baixa), isTrue);
    });

    test('fuzz fica dentro da faixa e respeita o intervalo máximo', () {
      final agora = DateTime.utc(2026, 3, 1);
      for (var seed = 0; seed < 50; seed++) {
        final s = FsrsScheduler(maximumInterval: 20);
        var c = FsrsCard.novo(agora);
        c = s.review(c, FsrsRating.easy, agora);
        final dias = c.due.difference(agora).inDays;
        expect(dias, inInclusiveRange(2, 20));
      }
    });

    test('serialização JSON preserva o estado', () {
      final s = FsrsScheduler(enableFuzzing: false);
      final agora = DateTime.utc(2026, 3, 1, 9);
      final c = s.review(FsrsCard.novo(agora), FsrsRating.good, agora);
      final volta = FsrsCard.fromJson(jsonDecode(jsonEncode(c.toJson())))!;
      expect(volta.state, c.state);
      expect(volta.step, c.step);
      expect(volta.stability, c.stability);
      expect(volta.difficulty, c.difficulty);
      expect(volta.due, c.due);
      expect(volta.lastReview, c.lastReview);
      expect(FsrsCard.fromJson('lixo'), isNull);
      expect(FsrsCard.fromJson({'due': 'x'}), isNull);
    });

    test('reschedule repete o histórico igual a revisões sucessivas', () {
      final s = FsrsScheduler(enableFuzzing: false);
      final t0 = DateTime.utc(2026, 1, 1, 8);
      final hist = [
        (rating: FsrsRating.good, when: t0),
        (rating: FsrsRating.good, when: t0.add(const Duration(minutes: 10))),
        (rating: FsrsRating.again, when: t0.add(const Duration(days: 4))),
        (
          rating: FsrsRating.good,
          when: t0.add(const Duration(days: 4, minutes: 12)),
        ),
      ];
      var manual = FsrsCard.novo(t0);
      for (final h in hist) {
        manual = s.review(manual, h.rating, h.when);
      }
      final replay = s.reschedule(hist.reversed);
      expect(replay.stability, manual.stability);
      expect(replay.difficulty, manual.difficulty);
      expect(replay.due, manual.due);
    });
  });
}

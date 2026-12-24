import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/anki_import.dart';
import 'package:tracker_editais/srs/fsrs.dart';
import 'package:tracker_editais/srs/revlog.dart';
import 'package:tracker_editais/srs/srs_config.dart';

void main() {
  test('revlog do Anki: descarta reagendamento manual e ordena', () {
    final r = converterRevlogAnki([
      {'id': 1700000500000, 'ease': 3, 'type': 1},
      {'id': 1700000000000, 'ease': 1, 'type': 0},
      {'id': 1700000900000, 'ease': 0, 'type': 4},
      {'id': 1700001000000, 'ease': 9, 'type': 1},
      {'id': 'x', 'ease': 3, 'type': 1},
    ]);
    expect(r.map((e) => e.rating), [1, 3]);
    expect(r.first.quando.isUtc, isTrue);
  });

  test('histórico importado gera srs FSRS e log com origem anki', () {
    final t0 = DateTime.utc(2026, 1, 1, 10);
    final hist = [
      (rating: 3, quando: t0),
      (rating: 3, quando: t0.add(const Duration(minutes: 10))),
      (rating: 3, quando: t0.add(const Duration(days: 3))),
      (rating: 1, quando: t0.add(const Duration(days: 15))),
    ];
    final r = aplicarHistoricoImportado(
      card: {'id': 'card_1', 'deckId': 'd'},
      historico: hist,
      config: const SrsConfig(algoritmo: AlgoritmoSrs.sm2),
      concursoId: 'k',
    );
    expect(r.log, hasLength(4));
    expect(r.log.every((e) => e['origem'] == 'anki'), isTrue);
    expect(r.log.last['estadoAnterior'], 'review');
    expect(r.srs['reviews'], 4);
    expect(r.srs['lapses'], 1);
    expect(r.srs['status'], 'learning');
    final esperado = FsrsScheduler(enableFuzzing: false).reschedule([
      for (final h in hist)
        (rating: FsrsRating.fromValue(h.rating), when: h.quando),
    ]);
    expect(FsrsCard.fromJson(r.srs['fsrs'])!.stability, esperado.stability);
    // O log importado é lido de volta pelo agrupador de histórico.
    expect(revlogPorCard(r.log)['card_1'], hasLength(4));
  });
}

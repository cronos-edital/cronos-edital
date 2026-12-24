import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/anki/apkg_export.dart';
import 'package:tracker_editais/anki/apkg_import.dart';
import 'package:tracker_editais/anki/apkg_leitor.dart';
import 'package:tracker_editais/srs/srs_config.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  final decks = <Map<String, dynamic>>[
    {'id': 'd1', 'concursoId': 'c1', 'nome': 'Direito', 'parentId': null},
    {
      'id': 'd2',
      'concursoId': 'c1',
      'nome': 'Constitucional',
      'parentId': 'd1',
    },
  ];
  final cards = <Map<String, dynamic>>[
    {
      'id': 'k1',
      'concursoId': 'c1',
      'deckId': 'd2',
      'type': 'flip',
      'front': 'Art. 5º <b>igualdade</b> <img src="m_1.png">',
      'back': 'Sim [sound:m_2.mp3]',
      'tags': ['cf88'],
      'srs': {
        'status': 'review',
        'ease': 2.3,
        'interval': 10,
        'reviews': 4,
        'lapses': 1,
        'nextReview': '2027-01-03T00:00:00.000',
        'lastReview': '2026-12-24T10:00:00.000',
        'fsrs': {
          'stability': 9.5,
          'difficulty': 5.2,
          'state': 2,
          'step': 0,
          'due': '2027-01-03T00:00:00Z',
        },
      },
    },
    {
      'id': 'k2',
      'concursoId': 'c1',
      'deckId': 'd1',
      'type': 'quiz',
      'front': 'Capital?',
      'options': ['Rio', 'Brasília'],
      'answer': 'B',
      'explanation': 'Desde 1960.',
      'suspended': true,
      'srs': {'status': 'new'},
    },
  ];
  final log = <Map<String, dynamic>>[
    {
      'cardId': 'k1',
      'rating': 3,
      'createdAt': '2026-12-20T10:00:00.000',
      'estadoAnterior': 'new',
      'intervaloNovo': 1,
    },
    {
      'cardId': 'k1',
      'rating': 1,
      'createdAt': '2026-12-22T10:00:00.000',
      'estadoAnterior': 'review',
      'intervaloAnterior': 3,
    },
  ];

  test(
    'exporta .apkg que volta a ser lido com baralhos, mídia, agendamento e histórico',
    () async {
      final bytes =
          await ExportadorAnki(
            lerMidia: (n) async => Uint8List.fromList(
              n == 'm_1.png' ? [137, 80, 78, 71] : [73, 68, 51],
            ),
          ).exportar(
            decks: decks,
            cards: cards,
            log: log,
            nomeConcurso: 'TRF',
            agora: DateTime(2026, 12, 24, 12),
          );
      final saida = Platform.environment['ANKI_EXPORT_OUT'];
      if (saida != null) File(saida).writeAsBytesSync(bytes);

      final col = await lerColecaoAnki(bytes);
      expect(col.formato, FormatoApkg.legado2);
      expect(
        col.baralhos.values.map((b) => b.join('::')),
        containsAll([
          'Cronos Edital::TRF::Direito::Constitucional',
          'Cronos Edital::TRF::Direito',
        ]),
      );
      expect(col.notas, hasLength(2));
      expect(col.midia.keys.toSet(), {'m_1.png', 'm_2.mp3'});
      expect(col.cards.where((c) => c.suspenso), hasLength(1));
      expect(col.revlog.values.expand((l) => l).map((r) => r.rating), [3, 1]);

      final r = converterColecaoAnki(
        col,
        concursoId: 'c2',
        decksExistentes: const [],
        cardsExistentes: const [],
        config: const SrsConfig(),
        agora: DateTime(2026, 12, 24, 12),
      );
      final k1 = r.cardsNovos.firstWhere(
        (c) => (c['front'] as String).contains('igualdade'),
      );
      expect(k1['front'], contains('<b>igualdade</b>'));
      expect(k1['back'], contains('[sound:'));
      expect(
        r.cardsNovos.firstWhere((c) => c['suspended'] == true)['front'],
        contains('Capital?'),
      );
      expect(r.revisoes, 2);
    },
  );

  test('guid estável por card', () {
    expect(ExportadorAnki.guidDoCard('k1'), ExportadorAnki.guidDoCard('k1'));
    expect(
      ExportadorAnki.guidDoCard('k1'),
      isNot(ExportadorAnki.guidDoCard('k2')),
    );
    expect(ExportadorAnki.guidDoCard('k1'), hasLength(10));
  });
}

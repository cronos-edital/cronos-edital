import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/anki/apkg_import.dart';
import 'package:tracker_editais/anki/importador_anki.dart';
import 'package:tracker_editais/ankidroid/importar_do_ankidroid.dart';
import 'package:tracker_editais/srs/srs_config.dart';

// Formato devolvido por AnkiDroidBridge.readDeck (Kotlin).
Map<Object?, Object?> _leitura({bool agendamento = true}) => {
  'decks': [
    {'id': 10, 'name': 'Direito'},
    {'id': 11, 'name': 'Direito::Constitucional'},
  ],
  'models': [
    {
      'id': 1,
      'name': 'Basic (and reversed card)',
      'type': 0,
      'fields': 'Front\u001fBack',
      'templates': [
        {
          'name': 'Card 1',
          'qfmt': '{{Front}}',
          'afmt': '{{FrontSide}}<hr id=answer>{{Back}}',
        },
        {
          'name': 'Card 2',
          'qfmt': '{{Back}}',
          'afmt': '{{FrontSide}}<hr id=answer>{{Front}}',
        },
      ],
    },
    {
      'id': 2,
      'name': 'Cloze',
      'type': 1,
      'fields': 'Text\u001fBack Extra',
      'templates': [
        {
          'name': 'Cloze',
          'qfmt': '{{cloze:Text}}',
          'afmt': '{{cloze:Text}}<br>{{Back Extra}}',
        },
      ],
    },
    {
      'id': 3,
      'name': 'Cronos Edital',
      'type': 0,
      'fields': 'Frente\u001fVerso\u001fExtra\u001fCronosId',
      'templates': [
        {'name': 'Cartão', 'qfmt': '{{Frente}}', 'afmt': '{{Verso}}'},
      ],
    },
  ],
  'notes': [
    {
      'id': 100,
      'guid': 'g100',
      'mid': 1,
      'flds': 'efêmero\u001fpassageiro',
      'tags': ' vocab ',
    },
    {
      'id': 101,
      'guid': 'g101',
      'mid': 2,
      'flds': 'A {{c1::crase}} e {{c2::fusão}}\u001fRegra',
      'tags': '',
    },
    {
      'id': 102,
      'guid': 'g102',
      'mid': 3,
      'flds': 'do app\u001fx\u001f\u001fcard_1',
      'tags': ' cronos_edital ',
    },
    {
      'id': 103,
      'guid': 'g103',
      'mid': 1,
      'flds': 'Mapa <img src="m.png">\u001f[sound:a.mp3]',
      'tags': '',
    },
  ],
  'cards': [
    {
      'nid': 100,
      'ord': 0,
      'did': 11,
      if (agendamento) ...{
        'id': 900,
        'type': 2,
        'queue': 2,
        'ivl': 10,
        'factor': 2300,
        'reps': 5,
        'lapses': 1,
        'stability': 12.5,
        'difficulty': 4.4,
        'lastReview': DateTime(2026, 12, 20).millisecondsSinceEpoch ~/ 1000,
      },
    },
    {
      'nid': 100,
      'ord': 1,
      'did': 11,
      if (agendamento) ...{'id': 901, 'type': 0, 'queue': -1},
    },
    {
      'nid': 101,
      'ord': 0,
      'did': 10,
      if (agendamento) ...{'id': 902, 'type': 0, 'queue': 0},
    },
    {
      'nid': 101,
      'ord': 1,
      'did': 10,
      if (agendamento) ...{'id': 903, 'type': 0, 'queue': 0},
    },
    {'nid': 102, 'ord': 0, 'did': 10},
    {'nid': 103, 'ord': 0, 'did': 10},
  ],
  'scheduling': agendamento,
};

void main() {
  final hoje = DateTime(2026, 12, 24, 10);

  ImportacaoAnki converter(
    Map<Object?, Object?> raw, {
    List<Map<String, dynamic>> cards = const [],
  }) => converterColecaoAnki(
    colecaoDoAnkiDroid(raw),
    concursoId: 'c1',
    decksExistentes: const [],
    cardsExistentes: cards,
    config: const SrsConfig(algoritmo: AlgoritmoSrs.fsrs),
    agora: hoje,
  );

  test(
    'converte baralho do AnkiDroid: reverso, cloze, subbaralho, agendamento, suspenso',
    () {
      final r = converter(_leitura());
      expect(
        r.cardsNovos,
        hasLength(5),
        reason: 'nota do tipo do próprio app fica de fora',
      );
      expect(r.decksNovos.map((d) => d['nome']), ['Direito', 'Constitucional']);
      final efemero = r.cardsNovos.firstWhere((c) => c['front'] == 'efêmero');
      expect(efemero['back'], 'passageiro');
      expect(efemero['deckId'], r.decksNovos.last['id']);
      expect(efemero['tags'], ['vocab']);
      final srs = efemero['srs'] as Map;
      expect(srs['status'], 'review');
      expect(srs['interval'], 10);
      expect(srs['nextReview'], '2026-12-30');
      expect(srs['reviews'], 5);
      expect(srs['lapses'], 1);
      expect((srs['fsrs'] as Map)['stability'], 12.5);
      final reverso = r.cardsNovos.firstWhere(
        (c) => c['front'] == 'passageiro',
      );
      expect(reverso['suspended'], isTrue);
      expect((reverso['srs'] as Map)['status'], 'new');
      expect(
        r.cardsNovos.where(
          (c) => (c['front'] as String).contains('class="cloze"'),
        ),
        hasLength(2),
      );
      expect(r.agendadosSemHistorico, 1);
      expect(r.midiaAusente, 1);
      final resumo = resumoImportacaoAnki(r, 'Direito');
      expect(resumo, contains('agendamento atual do AnkiDroid'));
      expect(resumo, contains('exporte o baralho'));
    },
  );

  test(
    'AnkiDroid antigo (sem colunas de agendamento): tudo entra como novo',
    () {
      final r = converter(_leitura(agendamento: false));
      expect(r.cardsNovos, hasLength(5));
      expect(
        r.cardsNovos.every((c) => (c['srs'] as Map)['status'] == 'new'),
        isTrue,
      );
      expect(r.agendadosSemHistorico, 0);
    },
  );

  test('importar de novo não duplica (mesmo guid + ordem)', () {
    final a = converter(_leitura());
    final b = converter(_leitura(), cards: a.cardsNovos);
    expect(b.cardsNovos, isEmpty);
    expect(b.duplicados, 5);
  });

  test('lista de baralhos tira os criados pelo app', () {
    final l = baralhosImportaveis(const [
      BaralhoAnkiDroid(1, 'Default'),
      BaralhoAnkiDroid(2, 'Cronos Edital'),
      BaralhoAnkiDroid(3, 'Cronos Edital::TRF'),
      BaralhoAnkiDroid(4, 'Inglês::Verbos'),
    ]);
    expect(l.map((b) => b.nome), ['Default', 'Inglês::Verbos']);
    expect(l.last.nivel, 1);
  });

  test('card em revisão sem data da última revisão vence hoje', () {
    final r = converter({
      ..._leitura(),
      'cards': [
        {
          'nid': 100,
          'ord': 0,
          'did': 10,
          'id': 1,
          'type': 2,
          'queue': 2,
          'ivl': 30,
          'factor': 2500,
        },
      ],
    });
    expect((r.cardsNovos.single['srs'] as Map)['nextReview'], '2026-12-24');
    expect((r.cardsNovos.single['srs'] as Map)['fsrs'], isNull);
  });
}

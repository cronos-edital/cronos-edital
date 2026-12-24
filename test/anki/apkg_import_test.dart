import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/anki/anki_template.dart';
import 'package:tracker_editais/anki/apkg_import.dart';
import 'package:tracker_editais/anki/apkg_leitor.dart';
import 'package:tracker_editais/anki/midia_flashcards.dart';
import 'package:tracker_editais/srs/srs_config.dart';

// Pacotes gerados pelo Anki oficial: tool/anki/gerar_fixtures_apkg.py
Uint8List _fixture(String n) => File('test/fixtures/anki/$n').readAsBytesSync();

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  for (final (arquivo, formato) in [
    ('novo.apkg', FormatoApkg.novo),
    ('legado.apkg', FormatoApkg.legado21),
  ]) {
    group(arquivo, () {
      late ColecaoAnki col;
      setUpAll(() async => col = await lerColecaoAnki(_fixture(arquivo)));

      test('lê formato, tipos de nota, baralhos aninhados, notas e cards', () {
        expect(col.formato, formato);
        final nomes = col.tipos.values.map((t) => t.nome).toSet();
        expect(
          nomes,
          containsAll(['Basic', 'Basic (and reversed card)', 'Cloze']),
        );
        final cloze = col.tipos.values.firstWhere((t) => t.nome == 'Cloze');
        expect(cloze.cloze, isTrue);
        expect(cloze.campos, ['Text', 'Back Extra']);
        expect(cloze.templates.single.frente, '{{cloze:Text}}');
        final basic = col.tipos.values.firstWhere((t) => t.nome == 'Basic');
        expect(basic.templates.single.verso, contains('<hr id=answer>'));
        expect(
          col.baralhos.values.map((b) => b.join('::')),
          containsAll(['Direito::Constitucional', 'Português']),
        );
        expect(col.notas, hasLength(5));
        expect(
          col.cards,
          hasLength(7),
          reason: 'reverso e 2 clozes geram cards extras',
        );
        expect(col.cards.where((c) => c.suspenso), hasLength(1));
        expect(col.revlog.values.fold<int>(0, (a, l) => a + l.length), 3);
      });

      test('mídia: nomes reais e bytes (PNG/WAV)', () {
        expect(col.midia.keys.toSet(), {'mapa.png', 'pronuncia.wav'});
        expect(col.midia['mapa.png']!.sublist(1, 4), 'PNG'.codeUnits);
        expect(
          String.fromCharCodes(col.midia['pronuncia.wav']!.sublist(0, 4)),
          'RIFF',
        );
      });

      test(
        'converte para o app: subbaralhos, cloze, reverso, tags, mídia, suspenso, histórico',
        () {
          final r = converterColecaoAnki(
            col,
            concursoId: 'c1',
            decksExistentes: [
              {
                'id': 'd_port',
                'concursoId': 'c1',
                'nome': 'português',
                'parentId': null,
              },
            ],
            cardsExistentes: const [],
            config: const SrsConfig(algoritmo: AlgoritmoSrs.fsrs),
            agora: DateTime.utc(2026, 12, 24),
          );
          expect(r.cardsNovos, hasLength(7));
          expect(
            r.decksNovos.map((d) => d['nome']),
            ['Direito', 'Constitucional'],
            reason: '"Português" já existia e é reaproveitado',
          );
          final direito = r.decksNovos.first;
          expect(r.decksNovos.last['parentId'], direito['id']);
          final porFrente = {for (final c in r.cardsNovos) c['front']: c};
          final c1 = porFrente.entries
              .firstWhere(
                (e) => (e.key as String).startsWith(
                  'A <span class="cloze">[fusão]</span>',
                ),
              )
              .value;
          expect(
            c1['front'],
            'A <span class="cloze">[fusão]</span> ocorre antes de palavra feminina.',
          );
          expect(c1['back'], contains('<span class="cloze">crase</span>'));
          expect(c1['back'], contains('Regra geral.'));
          expect(c1['deckId'], 'd_port');
          expect(c1['tags'], ['crase']);
          final c2 = r.cardsNovos.firstWhere(
            (c) => (c['front'] as String).contains(
              'palavra <span class="cloze">[...]</span>',
            ),
          );
          expect(c2['back'], contains('<span class="cloze">feminina</span>'));
          expect(porFrente['efêmero']!['back'], 'passageiro');
          expect(
            porFrente['passageiro']!['back'],
            'efêmero',
            reason: 'card reverso',
          );
          final art = porFrente['Art. 5º garante <b>igualdade</b>?']!;
          expect(art['back'], 'Sim, perante a lei.');
          expect(art['deckId'], r.decksNovos.last['id']);
          expect(
            (art['srs'] as Map)['status'],
            isNot('new'),
            reason: 'revlog aplicado',
          );
          final m = r.cardsNovos.firstWhere(
            (c) => (c['front'] as String).contains('<img'),
          );
          expect(
            m['front'],
            matches(RegExp(r'<img src="m_[0-9a-f]{16}\.png">')),
          );
          expect(m['back'], matches(RegExp(r'\[sound:m_[0-9a-f]{16}\.wav\]')));
          expect(m['midias'], hasLength(2));
          expect(r.midias, hasLength(2));
          expect(r.suspensos, 1);
          expect(r.revisoes, 3);
          expect(r.log, isNotEmpty);
        },
      );

      test('importar de novo não duplica', () {
        final cfg = const SrsConfig();
        final a = converterColecaoAnki(
          col,
          concursoId: 'c1',
          decksExistentes: const [],
          cardsExistentes: const [],
          config: cfg,
        );
        final b = converterColecaoAnki(
          col,
          concursoId: 'c1',
          decksExistentes: a.decksNovos,
          cardsExistentes: a.cardsNovos,
          config: cfg,
        );
        expect(b.cardsNovos, isEmpty);
        expect(b.decksNovos, isEmpty);
        expect(b.duplicados, 7);
      });
    });
  }

  group('template', () {
    test('seções condicionais, filtros e especiais', () {
      const ctx = ContextoTemplate(
        campos: {'Front': 'F', 'Back': '', 'Extra': '<i>x</i>'},
        tags: ['a', 'b'],
        baralho: ['Pai', 'Filho'],
      );
      expect(
        renderizarTemplate(
          '{{Front}}{{#Back}}[{{Back}}]{{/Back}}{{^Back}}sem{{/Back}} {{text:Extra}} {{Tags}} {{Subdeck}}',
          ctx,
          frente: true,
        ),
        'Fsem x a b Filho',
      );
      expect(
        renderizarTemplate('{{type:Front}}|{{hint:Front}}', ctx, frente: true),
        '|F',
      );
    });

    test(
      'verso sem <hr id=answer> tira a frente; cloze inexistente não gera card',
      () {
        const ctx = ContextoTemplate(
          campos: {'Text': '{{c2::b}}'},
          clozeAlvo: 1,
        );
        final r = renderizarCard(
          templateFrente: '{{cloze:Text}}',
          templateVerso: '{{cloze:Text}}',
          ctx: ctx,
        );
        expect(frenteVazia(r.frente), isTrue);
        final r2 = renderizarCard(
          templateFrente: 'Q {{F}}',
          templateVerso: '{{FrontSide}} R {{B}}',
          ctx: const ContextoTemplate(campos: {'F': '1', 'B': '2'}),
        );
        expect(r2.verso, 'R 2');
      },
    );
  });

  test('mídia: referências e renomeação', () {
    const h = '<img src="a b.png"> <IMG SRC=\'c.jpg\' width=3> [sound:d.mp3]';
    expect(midiasReferenciadas(h), {'a b.png', 'c.jpg', 'd.mp3'});
    expect(
      renomearMidias(h, {'a b.png': 'x.png', 'd.mp3': 'y.mp3'}),
      '<img src="x.png"> <IMG SRC=\'c.jpg\' width=3> [sound:y.mp3]',
    );
  });

  test('erros amigáveis', () async {
    await expectLater(
      lerColecaoAnki(Uint8List.fromList([1, 2, 3])),
      throwsFormatException,
    );
  });

  test('unicase vira nocase sem mudar o tamanho', () {
    final b = Uint8List.fromList(
      'x COLLATE unicase y COLLATE unicase'.codeUnits,
    );
    expect(
      String.fromCharCodes(neutralizarUnicase(b)),
      'x COLLATE nocase  y COLLATE nocase ',
    );
  });
}

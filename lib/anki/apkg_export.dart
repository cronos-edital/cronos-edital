import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import '../ankidroid/ankidroid_sync_service.dart';
import '../log_utils.dart';
import 'midia_flashcards.dart';

/// Gera um .apkg (formato clássico, `collection.anki2` esquema 11) que o
/// Anki desktop, o AnkiDroid e o AnkiMobile importam. Cada card do app vira
/// uma nota do tipo "Cronos Edital" (mesmo tipo usado na integração com o
/// AnkiDroid), com agendamento, histórico de revisões e mídia.
class ExportadorAnki {
  ExportadorAnki({Future<Uint8List?> Function(String nome)? lerMidia})
    : _lerMidia = lerMidia ?? _lerMidiaPadrao;

  final Future<Uint8List?> Function(String nome) _lerMidia;

  static Future<Uint8List?> _lerMidiaPadrao(String nome) async =>
      (await MidiaFlashcards.instancia()).ler(nome);

  static const _ddl = [
    'CREATE TABLE col (id integer PRIMARY KEY, crt integer NOT NULL, mod integer NOT NULL, '
        'scm integer NOT NULL, ver integer NOT NULL, dty integer NOT NULL, usn integer NOT NULL, '
        'ls integer NOT NULL, conf text NOT NULL, models text NOT NULL, decks text NOT NULL, '
        'dconf text NOT NULL, tags text NOT NULL)',
    'CREATE TABLE notes (id integer PRIMARY KEY, guid text NOT NULL, mid integer NOT NULL, '
        'mod integer NOT NULL, usn integer NOT NULL, tags text NOT NULL, flds text NOT NULL, '
        'sfld integer NOT NULL, csum integer NOT NULL, flags integer NOT NULL, data text NOT NULL)',
    'CREATE TABLE cards (id integer PRIMARY KEY, nid integer NOT NULL, did integer NOT NULL, '
        'ord integer NOT NULL, mod integer NOT NULL, usn integer NOT NULL, type integer NOT NULL, '
        'queue integer NOT NULL, due integer NOT NULL, ivl integer NOT NULL, factor integer NOT NULL, '
        'reps integer NOT NULL, lapses integer NOT NULL, left integer NOT NULL, odue integer NOT NULL, '
        'odid integer NOT NULL, flags integer NOT NULL, data text NOT NULL)',
    'CREATE TABLE revlog (id integer PRIMARY KEY, cid integer NOT NULL, usn integer NOT NULL, '
        'ease integer NOT NULL, ivl integer NOT NULL, lastIvl integer NOT NULL, factor integer NOT NULL, '
        'time integer NOT NULL, type integer NOT NULL)',
    'CREATE TABLE graves (usn integer NOT NULL, oid integer NOT NULL, type integer NOT NULL)',
    'CREATE INDEX ix_notes_usn ON notes (usn)',
    'CREATE INDEX ix_cards_usn ON cards (usn)',
    'CREATE INDEX ix_revlog_usn ON revlog (usn)',
    'CREATE INDEX ix_cards_nid ON cards (nid)',
    'CREATE INDEX ix_cards_sched ON cards (did, queue, due)',
    'CREATE INDEX ix_revlog_cid ON revlog (cid)',
    'CREATE INDEX ix_notes_csum ON notes (csum)',
  ];

  /// guid estável por card: reexportar atualiza a mesma nota no Anki.
  static String guidDoCard(String cardId) => base64Url
      .encode(sha1.convert(utf8.encode('cronos-edital:$cardId')).bytes)
      .substring(0, 10);

  static String _semHtml(String s) => s
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&')
      .trim();

  static int _csum(String campo) => int.parse(
    sha1.convert(utf8.encode(_semHtml(campo))).toString().substring(0, 8),
    radix: 16,
  );

  static DateTime? _dia(Object? v) {
    final s = v?.toString() ?? '';
    if (s.length < 10) return null;
    return DateTime.tryParse(s.substring(0, 10));
  }

  /// Exporta os [cards] (com seus [decks] e entradas de [log]).
  Future<Uint8List> exportar({
    required List<Map<String, dynamic>> decks,
    required List<Map<String, dynamic>> cards,
    required List<Map<String, dynamic>> log,
    required String nomeConcurso,
    bool comAgendamento = true,
    DateTime? agora,
  }) async {
    final instante = agora ?? DateTime.now();
    final hoje = DateTime(instante.year, instante.month, instante.day);
    final crt = hoje.millisecondsSinceEpoch ~/ 1000;
    final ms = instante.millisecondsSinceEpoch;
    final mod = ms ~/ 1000;
    const modeloId =
        1700000000001; // id fixo: reimportações reaproveitam o tipo
    final todosDecks = [...decks];

    // Baralhos: o caminho completo e todos os ancestrais.
    final idAnkiPorNome = <String, int>{};
    var seq = 0;
    int idDeck(String nome) =>
        idAnkiPorNome.putIfAbsent(nome, () => ms + 1000 + seq++);
    final deckDoCard = <String, int>{};
    for (final c in cards) {
      final d = todosDecks.where((x) => x['id'] == c['deckId']).firstOrNull;
      final nome = d == null
          ? 'Cronos Edital::$nomeConcurso'
          : AnkiDroidSyncService.nomeBaralhoAnki(todosDecks, d, nomeConcurso);
      final partes = nome.split('::');
      for (var i = 1; i <= partes.length; i++) {
        idDeck(partes.sublist(0, i).join('::'));
      }
      deckDoCard['${c['id']}'] = idDeck(nome);
    }
    final decksJson = <String, Object?>{
      '1': _deckJson(1, 'Default', mod),
      for (final e in idAnkiPorNome.entries)
        '${e.value}': _deckJson(e.value, e.key, mod),
    };

    final midiaUsada = <String>{};
    final notas = <Map<String, Object?>>[];
    final cartas = <Map<String, Object?>>[];
    final revlog = <Map<String, Object?>>[];
    final idsRevlog = <int>{};
    final logPorCard = <String, List<Map<String, dynamic>>>{};
    for (final l in log) {
      logPorCard.putIfAbsent('${l['cardId']}', () => []).add(l);
    }
    var posNovo = 1;
    for (var i = 0; i < cards.length; i++) {
      final c = cards[i];
      final id = '${c['id']}';
      final campos = AnkiDroidSyncService.camposDoCard(c);
      for (final f in campos) {
        midiaUsada.addAll(midiasReferenciadas(f));
      }
      final nid = ms + 100000 + i;
      final cid = ms + 600000 + i;
      notas.add({
        'id': nid,
        'guid': guidDoCard(id),
        'mid': modeloId,
        'mod': mod,
        'usn': -1,
        'tags': ' ${AnkiDroidSyncService.tagsDoCard(c).join(' ')} ',
        'flds': campos.join('\u001f'),
        'sfld': _semHtml(campos.first),
        'csum': _csum(campos.first),
        'flags': 0,
        'data': '',
      });
      final srs = c['srs'] is Map
          ? Map<String, dynamic>.from(c['srs'] as Map)
          : const <String, dynamic>{};
      var tipo = 0, fila = 0, due = posNovo, ivl = 0, fator = 0;
      final reps = (srs['reviews'] as num?)?.toInt() ?? 0;
      final lapsos = (srs['lapses'] as num?)?.toInt() ?? 0;
      var dados = <String, Object?>{};
      final status = '${srs['status'] ?? 'new'}';
      final proxima = _dia(srs['nextReview']);
      if (comAgendamento && status != 'new' && proxima != null) {
        tipo = 2;
        fila = 2;
        ivl = ((srs['interval'] as num?)?.round() ?? 1).clamp(1, 36500);
        // due de revisão = dias desde a criação da coleção (crt = hoje)
        due = proxima.difference(hoje).inDays;
        final ease = (srs['ease'] as num?)?.toDouble() ?? 2.5;
        fator = (ease * 1000).round().clamp(1300, 5000);
        final f = srs['fsrs'];
        if (f is Map && f['stability'] is num && f['difficulty'] is num) {
          dados = {
            's': double.parse((f['stability'] as num).toStringAsFixed(4)),
            'd': double.parse((f['difficulty'] as num).toStringAsFixed(4)),
          };
        }
        final ultima = DateTime.tryParse('${srs['lastReview'] ?? ''}');
        if (ultima != null) {
          dados['lrt'] = ultima.millisecondsSinceEpoch ~/ 1000;
        }
      } else {
        posNovo++;
      }
      if (c['suspended'] == true) fila = -1;
      cartas.add({
        'id': cid,
        'nid': nid,
        'did': deckDoCard[id],
        'ord': 0,
        'mod': mod,
        'usn': -1,
        'type': tipo,
        'queue': fila,
        'due': due,
        'ivl': ivl,
        'factor': fator,
        'reps': comAgendamento ? reps : 0,
        'lapses': comAgendamento ? lapsos : 0,
        'left': 0,
        'odue': 0,
        'odid': 0,
        'flags': 0,
        'data': jsonEncode(dados),
      });
      if (comAgendamento) {
        for (final l in logPorCard[id] ?? const <Map<String, dynamic>>[]) {
          final quando = DateTime.tryParse(
            '${l['createdAt'] ?? l['data'] ?? ''}',
          );
          final rating = (l['rating'] as num?)?.toInt();
          if (quando == null || rating == null || rating < 1 || rating > 4) {
            continue;
          }
          var rid = quando.millisecondsSinceEpoch;
          while (!idsRevlog.add(rid)) {
            rid++;
          }
          final antes = '${l['estadoAnterior'] ?? 'new'}';
          revlog.add({
            'id': rid,
            'cid': cid,
            'usn': -1,
            'ease': rating,
            'ivl': ((l['intervaloNovo'] as num?)?.round() ?? 0),
            'lastIvl': ((l['intervaloAnterior'] as num?)?.round() ?? 0),
            'factor': 2500,
            'time': ((l['duracaoMs'] as num?)?.toInt() ?? 0).clamp(0, 60000),
            'type': switch (antes) {
              'new' || 'learning' => 0,
              'relearning' => 2,
              _ => 1,
            },
          });
        }
      }
    }

    final colRow = {
      'id': 1,
      'crt': crt,
      'mod': ms,
      'scm': ms,
      'ver': 11,
      'dty': 0,
      'usn': 0,
      'ls': 0,
      'conf': jsonEncode({
        'activeDecks': [1],
        'curDeck': 1,
        'newSpread': 0,
        'collapseTime': 1200,
        'timeLim': 0,
        'estTimes': true,
        'dueCounts': true,
        'curModel': modeloId,
        'nextPos': posNovo,
        'sortType': 'noteFld',
        'sortBackwards': false,
        'addToCur': true,
        'schedVer': 2,
      }),
      'models': jsonEncode({'$modeloId': _modeloJson(modeloId, mod)}),
      'decks': jsonEncode(decksJson),
      'dconf': jsonEncode({'1': _dconfJson()}),
      'tags': '{}',
    };

    final dir = await getDatabasesPath();
    final caminho = '$dir/anki_export_${instante.microsecondsSinceEpoch}.anki2';
    Uint8List banco;
    try {
      final db = await openDatabase(caminho, singleInstance: false);
      try {
        await db.transaction((t) async {
          for (final s in _ddl) {
            await t.execute(s);
          }
          final b = t.batch();
          b.insert('col', colRow);
          for (final n in notas) {
            b.insert('notes', n);
          }
          for (final c in cartas) {
            b.insert('cards', c);
          }
          for (final r in revlog) {
            b.insert('revlog', r);
          }
          await b.commit(noResult: true);
        });
      } finally {
        await db.close();
      }
      banco = await databaseFactory.readDatabaseBytes(caminho);
    } finally {
      try {
        await deleteDatabase(caminho);
      } catch (e) {
        logErroTratado('ExportadorAnki[limpeza]', e);
      }
    }

    final zip = Archive();
    zip.add(ArchiveFile.bytes('collection.anki2', banco));
    final indice = <String, String>{};
    var n = 0;
    for (final nome in midiaUsada) {
      final b = await _lerMidia(nome);
      if (b == null) continue;
      zip.add(ArchiveFile.bytes('$n', b));
      indice['$n'] = nome;
      n++;
    }
    zip.add(ArchiveFile.string('media', jsonEncode(indice)));
    return ZipEncoder().encodeBytes(zip);
  }

  static Map<String, Object?> _deckJson(int id, String nome, int mod) => {
    'id': id,
    'mod': mod,
    'name': nome,
    'usn': -1,
    'lrnToday': [0, 0],
    'revToday': [0, 0],
    'newToday': [0, 0],
    'timeToday': [0, 0],
    'collapsed': false,
    'browserCollapsed': false,
    'desc': '',
    'dyn': 0,
    'conf': 1,
    'extendNew': 0,
    'extendRev': 0,
  };

  static Map<String, Object?> _modeloJson(int id, int mod) => {
    'id': id,
    'name': AnkiDroidSyncService.nomeTipoNota,
    'type': 0,
    'mod': mod,
    'usn': -1,
    'sortf': 0,
    'did': null,
    'tmpls': [
      {
        'name': 'Cartão',
        'ord': 0,
        'qfmt': AnkiDroidSyncService.templateFrente,
        'afmt': AnkiDroidSyncService.templateVerso,
        'bqfmt': '',
        'bafmt': '',
        'did': null,
        'bfont': '',
        'bsize': 0,
      },
    ],
    'flds': [
      for (var i = 0; i < AnkiDroidSyncService.campos.length; i++)
        {
          'name': AnkiDroidSyncService.campos[i],
          'ord': i,
          'sticky': false,
          'rtl': false,
          'font': 'Arial',
          'size': 20,
          'description': '',
        },
    ],
    'css': AnkiDroidSyncService.css,
    'latexPre':
        '\\documentclass[12pt]{article}\n\\special{papersize=3in,5in}\n'
        '\\usepackage[utf8]{inputenc}\n\\usepackage{amssymb,amsmath}\n'
        '\\pagestyle{empty}\n\\setlength{\\parindent}{0in}\n\\begin{document}\n',
    'latexPost': '\\end{document}',
    'latexsvg': false,
    'req': [
      [
        0,
        'any',
        [0],
      ],
    ],
    'tags': <String>[],
    'vers': <int>[],
  };

  static Map<String, Object?> _dconfJson() => {
    'id': 1,
    'mod': 0,
    'name': 'Default',
    'usn': 0,
    'maxTaken': 60,
    'autoplay': true,
    'timer': 0,
    'replayq': true,
    'dyn': false,
    'new': {
      'bury': false,
      'delays': [1.0, 10.0],
      'initialFactor': 2500,
      'ints': [1, 4, 0],
      'order': 1,
      'perDay': 20,
    },
    'rev': {
      'bury': false,
      'ease4': 1.3,
      'ivlFct': 1.0,
      'maxIvl': 36500,
      'perDay': 200,
      'hardFactor': 1.2,
    },
    'lapse': {
      'delays': [10.0],
      'leechAction': 1,
      'leechFails': 8,
      'minInt': 1,
      'mult': 0.0,
    },
  };
}

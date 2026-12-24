import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import '../log_utils.dart';

/// Imagens e áudios dos flashcards (vindos do Anki), guardados num banco
/// SQLite próprio — arquivo no Android/desktop, IndexedDB no navegador.
/// Os cards referenciam a mídia pelo nome (`<img src="nome">`,
/// `[sound:nome]`), como no Anki.
class MidiaFlashcards {
  MidiaFlashcards._(this._db);

  static const nomeBanco = 'flashcards_midia.db';
  static MidiaFlashcards? _inst;
  static Future<MidiaFlashcards>? _abrindo;

  final Database _db;
  final _cache = <String, Uint8List?>{};

  static Future<MidiaFlashcards> instancia() {
    if (_inst != null) return Future.value(_inst);
    return _abrindo ??= () async {
      final dir = await getDatabasesPath();
      final db = await openDatabase(
        '$dir/$nomeBanco',
        version: 1,
        onCreate: (db, _) => db.execute(
          'CREATE TABLE midia (nome TEXT PRIMARY KEY, bytes BLOB NOT NULL, '
          'tamanho INTEGER NOT NULL, criadoEm TEXT NOT NULL)',
        ),
      );
      return _inst = MidiaFlashcards._(db);
    }();
  }

  /// Fecha (testes).
  static Future<void> fechar() async {
    final i = _inst;
    _inst = null;
    _abrindo = null;
    await i?._db.close();
  }

  /// Nome estável pelo conteúdo: mesma mídia de pacotes diferentes não
  /// duplica, e nomes iguais com conteúdos diferentes não colidem.
  static String nomePorConteudo(String original, Uint8List bytes) {
    final h = sha1.convert(bytes).toString().substring(0, 16);
    final ponto = original.lastIndexOf('.');
    final ext = ponto > 0 && original.length - ponto <= 6
        ? original.substring(ponto).toLowerCase()
        : '';
    return 'm_$h$ext';
  }

  Future<void> gravarVarias(Map<String, Uint8List> midias) async {
    if (midias.isEmpty) return;
    final agora = DateTime.now().toIso8601String();
    final batch = _db.batch();
    for (final e in midias.entries) {
      batch.insert('midia', {
        'nome': e.key,
        'bytes': e.value,
        'tamanho': e.value.length,
        'criadoEm': agora,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      _cache[e.key] = e.value;
    }
    await batch.commit(noResult: true);
  }

  Future<Uint8List?> ler(String nome) async {
    if (_cache.containsKey(nome)) return _cache[nome];
    try {
      final r = await _db.query(
        'midia',
        columns: ['bytes'],
        where: 'nome = ?',
        whereArgs: [nome],
      );
      final b = r.isEmpty ? null : r.first['bytes'] as Uint8List?;
      if (_cache.length > 200) _cache.clear();
      _cache[nome] = b;
      return b;
    } catch (e) {
      logErroTratado('MidiaFlashcards.ler', e);
      return null;
    }
  }

  Future<Map<String, Uint8List>> lerVarias(Iterable<String> nomes) async {
    final out = <String, Uint8List>{};
    for (final n in nomes.toSet()) {
      final b = await ler(n);
      if (b != null) out[n] = b;
    }
    return out;
  }
}

/// Nomes de mídia referenciados num HTML de card.
Set<String> midiasReferenciadas(String html) => {
  for (final m in _reImg.allMatches(html)) _decodificar(_srcDe(m)),
  for (final m in _reSom.allMatches(html)) m[1]!.trim(),
};

final _reImg = RegExp(
  r'''<img[^>]*?\ssrc\s*=\s*(?:"([^"]+)"|'([^']+)'|([^\s>]+))''',
  caseSensitive: false,
);

String _srcDe(Match m) => m[1] ?? m[2] ?? m[3] ?? '';

String _decodificar(String s) {
  try {
    return Uri.decodeFull(s);
  } catch (_) {
    return s;
  }
}

final _reSom = RegExp(r'\[sound:([^\]]+)\]');

/// Troca nomes de mídia no HTML conforme [renomear] (nome antigo → novo).
/// Referências a mídia ausente ficam como estão.
String renomearMidias(String html, Map<String, String> renomear) {
  if (renomear.isEmpty) return html;
  var s = html.replaceAllMapped(_reImg, (m) {
    final src = _srcDe(m);
    final novo = renomear[_decodificar(src)] ?? renomear[src];
    if (novo == null) return m[0]!;
    return m[0]!.replaceFirst(src, novo);
  });
  s = s.replaceAllMapped(_reSom, (m) {
    final novo = renomear[m[1]!.trim()];
    return novo == null ? m[0]! : '[sound:$novo]';
  });
  return s;
}

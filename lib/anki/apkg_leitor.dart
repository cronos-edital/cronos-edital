import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:sqflite/sqflite.dart';

import '../log_utils.dart';
import 'protobuf_mini.dart';

/// Limites de segurança aplicados antes e durante a leitura de um .apkg.
class LimitesApkg {
  static const tamanhoMaximoArquivo = 300 * 1024 * 1024;
  static const tamanhoMaximoDescompactado = 800 * 1024 * 1024;
  static const tamanhoMaximoEntrada = 400 * 1024 * 1024;
  static const quantidadeMaximaEntradas = 60000;
  static const quantidadeMaximaNotas = 100000;
  static const tamanhoMaximoCampos = 1024 * 1024;
  static const quantidadeMaximaCampos = 100;
  static const tamanhoMaximoMidia = 25 * 1024 * 1024;
  static const totalMaximoMidia = 400 * 1024 * 1024;
  static const quantidadeMaximaRevlog = 2000000;
}

/// Formato do banco dentro do pacote.
enum FormatoApkg {
  /// Anki 2.1.50+: `collection.anki21b` (zstd), esquema 18, mídia em protobuf.
  novo,

  /// "Support older Anki versions": `collection.anki21`, esquema 11.
  legado21,

  /// Pacotes antigos: `collection.anki2`, esquema 11.
  legado2,

  /// Lido direto do AnkiDroid instalado (API de conteúdo, sem arquivo).
  ankidroid,
}

class TemplateAnki {
  const TemplateAnki(this.nome, this.frente, this.verso);
  final String nome;
  final String frente;
  final String verso;
}

class TipoNotaAnki {
  const TipoNotaAnki({
    required this.id,
    required this.nome,
    required this.cloze,
    required this.campos,
    required this.templates,
    this.css = '',
  });
  final int id;
  final String nome;
  final bool cloze;
  final List<String> campos;
  final List<TemplateAnki> templates;
  final String css;
}

class NotaAnki {
  const NotaAnki({
    required this.id,
    required this.guid,
    required this.tipoId,
    required this.tags,
    required this.campos,
  });
  final int id;
  final String guid;
  final int tipoId;
  final List<String> tags;
  final List<String> campos;
}

class CardAnki {
  const CardAnki({
    required this.id,
    required this.notaId,
    required this.baralhoId,
    required this.ord,
    required this.tipo,
    required this.fila,
    required this.intervalo,
    required this.fator,
    required this.vencimento,
    this.dados = '',
    this.revisoes,
    this.lapsos,
    this.estabilidade,
    this.dificuldade,
    this.ultimaRevisao,
  });
  final int id;
  final int notaId;

  /// Baralho real (se o card estava num baralho filtrado, o original).
  final int baralhoId;
  final int ord;

  /// 0 novo, 1 aprendendo, 2 revisão, 3 reaprendendo.
  final int tipo;

  /// -1 suspenso, -2/-3 enterrado.
  final int fila;
  final int intervalo;
  final int fator;
  final int vencimento;
  final String dados;

  /// Estado lido direto do AnkiDroid (quando não há revlog disponível).
  final int? revisoes;
  final int? lapsos;
  final double? estabilidade;
  final double? dificuldade;
  final DateTime? ultimaRevisao;

  bool get suspenso => fila == -1;
}

/// Uma linha da tabela `revlog` do Anki já validada.
class RevisaoAnki {
  const RevisaoAnki({required this.quando, required this.rating});
  final DateTime quando;

  /// Nota 1–4 (Again/Hard/Good/Easy).
  final int rating;
}

/// Converte linhas `revlog` (id em ms, ease, type) em [RevisaoAnki],
/// descartando reagendamentos manuais (type 4 / ease 0) e valores fora da
/// faixa.
List<RevisaoAnki> converterRevlogAnki(Iterable<Map<String, Object?>> linhas) {
  final saida = <RevisaoAnki>[];
  for (final l in linhas) {
    final id = l['id'];
    final ease = l['ease'];
    final type = l['type'];
    if (id is! int || ease is! int) continue;
    if (type == 4 || type == 5 || ease < 1 || ease > 4) continue;
    if (id <= 0) continue;
    saida.add(
      RevisaoAnki(
        quando: DateTime.fromMillisecondsSinceEpoch(id, isUtc: true),
        rating: ease,
      ),
    );
  }
  saida.sort((a, b) => a.quando.compareTo(b.quando));
  return saida;
}

/// Coleção do Anki lida de um .apkg/.colpkg.
class ColecaoAnki {
  ColecaoAnki({
    required this.formato,
    required this.tipos,
    required this.baralhos,
    required this.notas,
    required this.cards,
    required this.revlog,
    required this.midia,
    this.midiaIgnorada = 0,
  });

  final FormatoApkg formato;
  final Map<int, TipoNotaAnki> tipos;

  /// id → caminho (ex.: ['Direito', 'Constitucional']).
  final Map<int, List<String>> baralhos;
  final List<NotaAnki> notas;
  final List<CardAnki> cards;

  /// id do card → revisões em ordem.
  final Map<int, List<RevisaoAnki>> revlog;

  /// nome do arquivo → bytes.
  final Map<String, Uint8List> midia;

  /// Arquivos de mídia descartados por limite de tamanho.
  final int midiaIgnorada;
}

const _magicZstd = [0x28, 0xb5, 0x2f, 0xfd];

bool _ehZstd(List<int> b) =>
    b.length >= 4 &&
    b[0] == _magicZstd[0] &&
    b[1] == _magicZstd[1] &&
    b[2] == _magicZstd[2] &&
    b[3] == _magicZstd[3];

Uint8List _talvezZstd(Uint8List b, {required int limite}) {
  if (!_ehZstd(b)) return b;
  Uint8List out;
  try {
    out = ZstdDecoder().decodeBytes(b, maxOutputSize: limite + 1);
  } catch (e) {
    logErroTratado('lerColecaoAnki[zstd]', e);
    throw const FormatException(
      'Conteúdo compactado do .apkg inválido ou grande demais.',
    );
  }
  if (out.length > limite) {
    throw const FormatException('Conteúdo do .apkg grande demais.');
  }
  return Uint8List.fromList(out);
}

/// O Anki 2.1.50+ declara colunas `COLLATE unicase`, uma ordenação que só
/// existe dentro do Anki. O SQLite do app recusa tocar nessas tabelas sem
/// ela; trocamos o nome por `nocase ` (mesmo tamanho) só no texto do esquema.
/// As consultas daqui não dependem da ordenação.
Uint8List neutralizarUnicase(Uint8List db) {
  final alvo = ascii.encode('COLLATE unicase');
  final novo = ascii.encode('COLLATE nocase ');
  final out = Uint8List.fromList(db);
  var i = 0;
  while (i <= out.length - alvo.length) {
    var igual = true;
    for (var j = 0; j < alvo.length; j++) {
      if (out[i + j] != alvo[j]) {
        igual = false;
        break;
      }
    }
    if (igual) {
      out.setRange(i, i + alvo.length, novo);
      i += alvo.length;
    } else {
      i++;
    }
  }
  return out;
}

/// Lê um .apkg ou .colpkg (bytes) — Android, desktop e web.
Future<ColecaoAnki> lerColecaoAnki(Uint8List bytes) async {
  if (bytes.length > LimitesApkg.tamanhoMaximoArquivo) {
    throw const FormatException('O arquivo do Anki excede o limite de 300 MB.');
  }
  Archive zip;
  try {
    var entradas = 0;
    var total = 0;
    zip = ZipDecoder().decodeBytes(
      bytes,
      verify: false,
      callback: (f) {
        final nome = f.name.replaceAll('\\', '/');
        if (nome.startsWith('/') || nome.split('/').contains('..')) {
          throw const FormatException('O pacote contém um caminho inválido.');
        }
        entradas++;
        total += f.size;
        if (entradas > LimitesApkg.quantidadeMaximaEntradas) {
          throw const FormatException('O pacote tem arquivos demais.');
        }
        if (total > LimitesApkg.tamanhoMaximoDescompactado) {
          throw const FormatException(
            'O pacote descompactado é grande demais.',
          );
        }
      },
    );
  } catch (e) {
    if (e is FormatException) rethrow;
    logErroTratado('lerColecaoAnki[zip]', e);
    throw const FormatException(
      'Esse arquivo não é um .apkg válido — confirme se escolheu o arquivo certo.',
    );
  }
  ArchiveFile? entrada(String nome) {
    for (final f in zip.files) {
      if (f.isFile && f.name == nome) return f;
    }
    return null;
  }

  Uint8List lerEntrada(ArchiveFile f) {
    if (f.size > LimitesApkg.tamanhoMaximoEntrada) {
      throw const FormatException('Arquivo interno do .apkg grande demais.');
    }
    final b = f.readBytes();
    if (b == null) {
      throw const FormatException('Não foi possível ler o .apkg.');
    }
    return Uint8List.fromList(b);
  }

  FormatoApkg formato;
  Uint8List banco;
  final b21b = entrada('collection.anki21b');
  final b21 = entrada('collection.anki21');
  final b2 = entrada('collection.anki2');
  if (b21b != null) {
    formato = FormatoApkg.novo;
    banco = _talvezZstd(
      lerEntrada(b21b),
      limite: LimitesApkg.tamanhoMaximoEntrada,
    );
  } else if (b21 != null) {
    formato = FormatoApkg.legado21;
    banco = lerEntrada(b21);
  } else if (b2 != null) {
    formato = FormatoApkg.legado2;
    banco = lerEntrada(b2);
  } else {
    throw const FormatException(
      'Arquivo inválido: não encontrei a coleção do Anki dentro do pacote.',
    );
  }

  final dir = await getDatabasesPath();
  final caminho =
      '$dir/anki_import_${DateTime.now().microsecondsSinceEpoch}.sqlite';
  await databaseFactory.writeDatabaseBytes(caminho, neutralizarUnicase(banco));
  try {
    final db = await openDatabase(
      caminho,
      readOnly: true,
      singleInstance: false,
    );
    try {
      final colecao = await _lerBanco(db, formato);
      final (midia, ignorada) = _lerMidia(zip, formato, entrada, lerEntrada);
      return ColecaoAnki(
        formato: formato,
        tipos: colecao.tipos,
        baralhos: colecao.baralhos,
        notas: colecao.notas,
        cards: colecao.cards,
        revlog: colecao.revlog,
        midia: midia,
        midiaIgnorada: ignorada,
      );
    } finally {
      await db.close();
    }
  } finally {
    try {
      await deleteDatabase(caminho);
    } catch (e) {
      logErroTratado('lerColecaoAnki[limpeza]', e);
    }
  }
}

Future<bool> _temTabela(Database db, String nome) async => (await db.rawQuery(
  "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
  [nome],
)).isNotEmpty;

typedef _Banco = ({
  Map<int, TipoNotaAnki> tipos,
  Map<int, List<String>> baralhos,
  List<NotaAnki> notas,
  List<CardAnki> cards,
  Map<int, List<RevisaoAnki>> revlog,
});

int _int(Object? v) =>
    v is int ? v : (v is num ? v.toInt() : int.tryParse('$v') ?? 0);

Future<_Banco> _lerBanco(Database db, FormatoApkg formato) async {
  if (!await _temTabela(db, 'notes') || !await _temTabela(db, 'cards')) {
    throw const FormatException(
      'A coleção do Anki não tem as tabelas de notas e cards.',
    );
  }
  final novo = await _temTabela(db, 'notetypes');
  final tipos = <int, TipoNotaAnki>{};
  final baralhos = <int, List<String>>{};
  final filtrados = <int>{};

  if (novo) {
    final campos = <int, List<(int, String)>>{};
    for (final r in await db.rawQuery('SELECT ntid, ord, name FROM fields')) {
      campos.putIfAbsent(_int(r['ntid']), () => []).add((
        _int(r['ord']),
        '${r['name']}',
      ));
    }
    final templates = <int, List<(int, TemplateAnki)>>{};
    for (final r in await db.rawQuery(
      'SELECT ntid, ord, name, config FROM templates',
    )) {
      final cfg = ProtoLeitor.campos(_blob(r['config']));
      String txt(int n) => cfg[n]?.isNotEmpty == true
          ? utf8.decode(cfg[n]!.first as Uint8List, allowMalformed: true)
          : '';
      templates.putIfAbsent(_int(r['ntid']), () => []).add((
        _int(r['ord']),
        TemplateAnki('${r['name']}', txt(1), txt(2)),
      ));
    }
    for (final r in await db.rawQuery(
      'SELECT id, name, config FROM notetypes',
    )) {
      final id = _int(r['id']);
      final cfg = ProtoLeitor.campos(_blob(r['config']));
      final kind = cfg[1]?.isNotEmpty == true ? cfg[1]!.first as int : 0;
      final css = cfg[3]?.isNotEmpty == true
          ? utf8.decode(cfg[3]!.first as Uint8List, allowMalformed: true)
          : '';
      final f = (campos[id] ?? [])..sort((a, b) => a.$1.compareTo(b.$1));
      final t = (templates[id] ?? [])..sort((a, b) => a.$1.compareTo(b.$1));
      tipos[id] = TipoNotaAnki(
        id: id,
        nome: '${r['name']}',
        cloze: kind == 1,
        campos: [for (final x in f) x.$2],
        templates: [for (final x in t) x.$2],
        css: css,
      );
    }
    for (final r in await db.rawQuery('SELECT id, name, kind FROM decks')) {
      final id = _int(r['id']);
      baralhos[id] = '${r['name']}'.split('\u001f');
      // DeckKind: campo 1 = normal, 2 = filtrado.
      final kind = ProtoLeitor.campos(_blob(r['kind']));
      if (kind.containsKey(2)) filtrados.add(id);
    }
  } else {
    final col = await db.rawQuery('SELECT models, decks FROM col LIMIT 1');
    if (col.isEmpty) {
      throw const FormatException(
        'A coleção do Anki está vazia ou corrompida.',
      );
    }
    final models = jsonDecode('${col.first['models']}') as Map;
    for (final e in models.entries) {
      final m = e.value as Map;
      final id = _int(m['id'] ?? e.key);
      final flds = [...(m['flds'] as List? ?? const [])]
        ..sort((a, b) => _int(a['ord']).compareTo(_int(b['ord'])));
      final tmpls = [...(m['tmpls'] as List? ?? const [])]
        ..sort((a, b) => _int(a['ord']).compareTo(_int(b['ord'])));
      tipos[id] = TipoNotaAnki(
        id: id,
        nome: '${m['name'] ?? 'Tipo'}',
        cloze: _int(m['type']) == 1,
        campos: [for (final f in flds) '${f['name']}'],
        templates: [
          for (final t in tmpls)
            TemplateAnki(
              '${t['name']}',
              '${t['qfmt'] ?? ''}',
              '${t['afmt'] ?? ''}',
            ),
        ],
        css: '${m['css'] ?? ''}',
      );
    }
    final decks = jsonDecode('${col.first['decks']}') as Map;
    for (final e in decks.entries) {
      final d = e.value as Map;
      final id = _int(d['id'] ?? e.key);
      baralhos[id] = '${d['name'] ?? 'Baralho'}'.split('::');
      if (_int(d['dyn']) == 1) filtrados.add(id);
    }
  }

  final qtd =
      Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM notes')) ??
      0;
  if (qtd > LimitesApkg.quantidadeMaximaNotas) {
    throw const FormatException('A coleção tem notas demais (máx. 100 mil).');
  }
  final notas = <NotaAnki>[];
  for (final r in await db.rawQuery(
    'SELECT id, guid, mid, tags, flds FROM notes',
  )) {
    final flds = '${r['flds'] ?? ''}';
    if (flds.length > LimitesApkg.tamanhoMaximoCampos) {
      throw const FormatException('Uma nota tem campos grandes demais.');
    }
    final campos = flds.split('\u001f');
    if (campos.length > LimitesApkg.quantidadeMaximaCampos) {
      throw const FormatException('Uma nota tem campos demais.');
    }
    notas.add(
      NotaAnki(
        id: _int(r['id']),
        guid: '${r['guid'] ?? ''}',
        tipoId: _int(r['mid']),
        tags: '${r['tags'] ?? ''}'
            .split(RegExp(r'\s+'))
            .where((t) => t.isNotEmpty)
            .toList(),
        campos: campos,
      ),
    );
  }
  final temData = (await db.rawQuery(
    'PRAGMA table_info(cards)',
  )).any((c) => c['name'] == 'data');
  final cards = <CardAnki>[];
  for (final r in await db.rawQuery(
    'SELECT id, nid, did, odid, ord, type, queue, ivl, factor, due'
    '${temData ? ', data' : ''} FROM cards',
  )) {
    final did = _int(r['did']);
    final odid = _int(r['odid']);
    cards.add(
      CardAnki(
        id: _int(r['id']),
        notaId: _int(r['nid']),
        baralhoId:
            odid != 0 && (filtrados.contains(did) || !baralhos.containsKey(did))
            ? odid
            : did,
        ord: _int(r['ord']),
        tipo: _int(r['type']),
        fila: _int(r['queue']),
        intervalo: _int(r['ivl']),
        fator: _int(r['factor']),
        vencimento: _int(r['due']),
        dados: '${r['data'] ?? ''}',
      ),
    );
  }
  final revlog = <int, List<RevisaoAnki>>{};
  if (await _temTabela(db, 'revlog')) {
    final porCard = <int, List<Map<String, Object?>>>{};
    for (final r in await db.rawQuery(
      'SELECT cid, id, ease, type FROM revlog ORDER BY id '
      'LIMIT ${LimitesApkg.quantidadeMaximaRevlog}',
    )) {
      porCard.putIfAbsent(_int(r['cid']), () => []).add(r);
    }
    for (final e in porCard.entries) {
      final l = converterRevlogAnki(e.value);
      if (l.isNotEmpty) revlog[e.key] = l;
    }
  }
  return (
    tipos: tipos,
    baralhos: baralhos,
    notas: notas,
    cards: cards,
    revlog: revlog,
  );
}

Uint8List _blob(Object? v) {
  if (v is Uint8List) return v;
  if (v is List<int>) return Uint8List.fromList(v);
  return Uint8List(0);
}

(Map<String, Uint8List>, int) _lerMidia(
  Archive zip,
  FormatoApkg formato,
  ArchiveFile? Function(String) entrada,
  Uint8List Function(ArchiveFile) lerEntrada,
) {
  final mapa = entrada('media');
  if (mapa == null) return (const {}, 0);
  final indice = <String, String>{}; // nome no zip → nome real
  final bruto = lerEntrada(mapa);
  try {
    if (_ehZstd(bruto)) {
      // MediaEntries { repeated MediaEntry entries = 1; }
      // MediaEntry { string name = 1; uint32 size = 2; bytes sha1 = 3;
      //              optional uint32 legacy_zip_filename = 255; }
      final b = _talvezZstd(bruto, limite: 64 * 1024 * 1024);
      final r = ProtoLeitor(b);
      var i = 0;
      while (!r.fim) {
        final (n, t) = r.proximo();
        if (n != 1 || t != 2) {
          r.pular(t);
          continue;
        }
        final e = ProtoLeitor.campos(r.bytes());
        final nome = e[1]?.isNotEmpty == true
            ? utf8.decode(e[1]!.first as Uint8List, allowMalformed: true)
            : '';
        final noZip = e[255]?.isNotEmpty == true ? '${e[255]!.first}' : '$i';
        if (nome.isNotEmpty) indice[noZip] = nome;
        i++;
      }
    } else {
      final m = jsonDecode(utf8.decode(bruto, allowMalformed: true));
      if (m is Map) {
        m.forEach((k, v) => indice['$k'] = '$v');
      }
    }
  } catch (e) {
    logErroTratado('lerColecaoAnki[media]', e);
    return (const {}, 0);
  }
  final out = <String, Uint8List>{};
  var total = 0;
  var ignorada = 0;
  for (final e in indice.entries) {
    final f = entrada(e.key);
    final nome = _nomeSeguro(e.value);
    if (f == null || nome == null) continue;
    if (f.size > LimitesApkg.tamanhoMaximoMidia) {
      ignorada++;
      continue;
    }
    try {
      final b = _talvezZstd(
        lerEntrada(f),
        limite: LimitesApkg.tamanhoMaximoMidia,
      );
      if (b.length > LimitesApkg.tamanhoMaximoMidia ||
          total + b.length > LimitesApkg.totalMaximoMidia) {
        ignorada++;
        continue;
      }
      total += b.length;
      out[nome] = b;
    } catch (err) {
      logErroTratado('lerColecaoAnki[media:${e.value}]', err);
      ignorada++;
    }
  }
  return (out, ignorada);
}

/// Nome de mídia sem caminho (nada de `../`).
String? _nomeSeguro(String nome) {
  final n = nome.replaceAll('\\', '/').split('/').last.trim();
  if (n.isEmpty || n == '.' || n == '..') return null;
  return n;
}

import 'dart:typed_data';

import '../anki/apkg_leitor.dart';
import 'ankidroid_sync_service.dart';

/// Baralho do AnkiDroid para escolher na importação.
class BaralhoAnkiDroid {
  const BaralhoAnkiDroid(this.id, this.nome);
  final int id;

  /// Caminho completo (`Pai::Filho`).
  final String nome;

  List<String> get caminho => nome.split('::');
  int get nivel => caminho.length - 1;
}

/// Baralhos que fazem sentido importar: tira o "Default" vazio e os baralhos
/// que o próprio app criou no AnkiDroid (`Cronos Edital::…`), cujos cards já
/// estão no app.
List<BaralhoAnkiDroid> baralhosImportaveis(List<BaralhoAnkiDroid> todos) {
  final raiz = AnkiDroidSyncService.raizBaralhos;
  return todos
      .where((b) => b.nome != raiz && !b.nome.startsWith('$raiz::'))
      .toList()
    ..sort((a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()));
}

int _int(Object? v, [int padrao = 0]) => v is num ? v.toInt() : padrao;
int? _intOuNulo(Object? v) => v is num ? v.toInt() : null;
double? _double(Object? v) => v is num ? v.toDouble() : null;

/// Converte a resposta de `readDeck` (ponte Kotlin) numa [ColecaoAnki], para
/// passar pelo mesmo caminho da importação de .apkg. Notas do tipo do próprio
/// app são ignoradas (já existem aqui).
ColecaoAnki colecaoDoAnkiDroid(Map<Object?, Object?> raw) {
  final tipos = <int, TipoNotaAnki>{};
  for (final m in (raw['models'] as List? ?? const []).whereType<Map>()) {
    final id = _int(m['id']);
    final nome = '${m['name'] ?? ''}';
    if (nome == AnkiDroidSyncService.nomeTipoNota) continue;
    final templates = [
      for (final t in (m['templates'] as List? ?? const []).whereType<Map>())
        TemplateAnki(
          '${t['name'] ?? ''}',
          '${t['qfmt'] ?? ''}',
          '${t['afmt'] ?? ''}',
        ),
    ];
    final cloze =
        _int(m['type']) == 1 ||
        (m['type'] == null &&
            templates.any((t) => t.frente.contains('{{cloze:')));
    tipos[id] = TipoNotaAnki(
      id: id,
      nome: nome,
      cloze: cloze,
      campos: '${m['fields'] ?? ''}'.split('\u001f'),
      templates: templates,
    );
  }
  final baralhos = <int, List<String>>{
    for (final d in (raw['decks'] as List? ?? const []).whereType<Map>())
      _int(d['id']): '${d['name'] ?? ''}'.split('::'),
  };
  final notas = <NotaAnki>[
    for (final n in (raw['notes'] as List? ?? const []).whereType<Map>())
      if (tipos.containsKey(_int(n['mid'])))
        NotaAnki(
          id: _int(n['id']),
          guid: '${n['guid'] ?? n['id']}',
          tipoId: _int(n['mid']),
          tags: '${n['tags'] ?? ''}'
              .split(' ')
              .map((t) => t.trim())
              .where((t) => t.isNotEmpty)
              .toList(),
          campos: '${n['flds'] ?? ''}'.split('\u001f'),
        ),
  ];
  final idsNotas = {for (final n in notas) n.id};
  var seq = 0;
  final cards = <CardAnki>[
    for (final c in (raw['cards'] as List? ?? const []).whereType<Map>())
      if (idsNotas.contains(_int(c['nid'])))
        CardAnki(
          id: _intOuNulo(c['id']) ?? -(++seq),
          notaId: _int(c['nid']),
          baralhoId: _int(c['did']),
          ord: _int(c['ord']),
          tipo: _int(c['type']),
          fila: _int(c['queue']),
          intervalo: _int(c['ivl']),
          fator: _int(c['factor']),
          vencimento: 0,
          revisoes: _intOuNulo(c['reps']),
          lapsos: _intOuNulo(c['lapses']),
          estabilidade: _double(c['stability']),
          dificuldade: _double(c['difficulty']),
          ultimaRevisao:
              _intOuNulo(c['lastReview']) == null || _int(c['lastReview']) <= 0
              ? null
              : DateTime.fromMillisecondsSinceEpoch(
                  _int(c['lastReview']) * 1000,
                ),
        ),
  ];
  return ColecaoAnki(
    formato: FormatoApkg.ankidroid,
    tipos: tipos,
    baralhos: baralhos,
    notas: notas,
    cards: cards,
    revlog: const {},
    midia: <String, Uint8List>{},
  );
}

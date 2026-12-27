import 'package:flutter/material.dart';

import '../anki/apkg_import.dart';
import '../anki/importador_anki.dart';
import '../ankidroid/importar_do_ankidroid.dart';

/// Texto simples de um campo de card (sem HTML, cloze nem espacos extras).
String textoSimplesCard(Object? bruto) {
  var s = (bruto ?? '').toString();
  s = s.replaceAllMapped(
    RegExp(r'\{\{c\d+::(.*?)(::.*?)?\}\}'),
    (m) => m.group(1) ?? '',
  );
  s = s.replaceAll(RegExp(r'<[^>]*>'), ' ');
  s = s
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"');
  return s.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Mostra uma lista pesquisavel dos cards a importar, com filtro por baralho
/// (dropdown) e caixas de selecao. Devolve a importacao so com os cards
/// marcados, ou null se o usuario cancelar.
Future<ImportacaoAnki?> selecionarCardsAnki(
  BuildContext context, {
  required ImportacaoAnki resultado,
  required String origem,
  List<Map<String, dynamic>> decksExistentes = const [],
}) {
  return showDialog<ImportacaoAnki>(
    context: context,
    builder: (_) => _DialogoSelecao(
      resultado: resultado,
      origem: origem,
      decksExistentes: decksExistentes,
    ),
  );
}

class _DialogoSelecao extends StatefulWidget {
  const _DialogoSelecao({
    required this.resultado,
    required this.origem,
    required this.decksExistentes,
  });

  final ImportacaoAnki resultado;
  final String origem;
  final List<Map<String, dynamic>> decksExistentes;

  @override
  State<_DialogoSelecao> createState() => _DialogoSelecaoState();
}

class _DialogoSelecaoState extends State<_DialogoSelecao> {
  final _busca = TextEditingController();
  late final Set<String> _marcados;
  late final Map<String, String> _nomeDeck;
  late final List<_Item> _itens;
  String? _deckFiltro;
  String _q = '';

  @override
  void initState() {
    super.initState();
    final todos = [...widget.decksExistentes, ...widget.resultado.decksNovos];
    final porId = {for (final d in todos) d['id'].toString(): d};
    String caminho(String id) {
      final partes = <String>[];
      String? atual = id;
      var guarda = 0;
      while (atual != null && porId.containsKey(atual) && guarda++ < 20) {
        final d = porId[atual]!;
        partes.insert(0, '${d['nome'] ?? d['name'] ?? 'Baralho'}');
        atual = d['parentId']?.toString();
      }
      return partes.isEmpty ? 'Baralho' : partes.join(' › ');
    }

    _nomeDeck = {for (final id in porId.keys) id: caminho(id)};
    _itens = [
      for (final c in widget.resultado.cardsNovos)
        _Item(
          id: c['id'].toString(),
          deckId: c['deckId']?.toString() ?? '',
          frente: textoSimplesCard(c['front']),
          verso: textoSimplesCard(c['back']),
          suspenso: c['suspended'] == true,
        ),
    ];
    _marcados = {for (final i in _itens) i.id};
  }

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  List<_Item> get _visiveis {
    final q = _q.toLowerCase();
    return [
      for (final i in _itens)
        if ((_deckFiltro == null || i.deckId == _deckFiltro) &&
            (q.isEmpty ||
                i.frente.toLowerCase().contains(q) ||
                i.verso.toLowerCase().contains(q)))
          i,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final visiveis = _visiveis;
    final todosVisiveisMarcados =
        visiveis.isNotEmpty && visiveis.every((i) => _marcados.contains(i.id));
    final algum = visiveis.any((i) => _marcados.contains(i.id));
    final decksComCards = {for (final i in _itens) i.deckId}.toList()
      ..sort((a, b) => (_nomeDeck[a] ?? '').compareTo(_nomeDeck[b] ?? ''));
    final tela = MediaQuery.sizeOf(context);

    return AlertDialog(
      title: Text('Importar de ${widget.origem}'),
      content: SizedBox(
        width: 560,
        height: tela.height * 0.65,
        child: Column(
          children: [
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Resumo da importação'),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    resumoImportacaoAnki(widget.resultado, widget.origem),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
            TextField(
              controller: _busca,
              onChanged: (v) => setState(() => _q = v.trim()),
              decoration: InputDecoration(
                hintText: 'Buscar na frente ou no verso...',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                border: const OutlineInputBorder(),
                suffixIcon: _q.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        tooltip: 'Limpar busca',
                        onPressed: () => setState(() {
                          _busca.clear();
                          _q = '';
                        }),
                      ),
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: _deckFiltro,
              decoration: const InputDecoration(
                labelText: 'Baralho',
                isDense: true,
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Todos os baralhos'),
                ),
                for (final id in decksComCards)
                  DropdownMenuItem<String?>(
                    value: id,
                    child: Text(
                      _nomeDeck[id] ?? 'Baralho',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _deckFiltro = v),
            ),
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              tristate: true,
              value: todosVisiveisMarcados ? true : (algum ? null : false),
              title: Text('Selecionar os ${visiveis.length} exibidos'),
              onChanged: visiveis.isEmpty
                  ? null
                  : (_) => setState(() {
                      if (todosVisiveisMarcados) {
                        _marcados.removeAll(visiveis.map((i) => i.id));
                      } else {
                        _marcados.addAll(visiveis.map((i) => i.id));
                      }
                    }),
            ),
            const Divider(height: 1),
            Expanded(
              child: visiveis.isEmpty
                  ? const Center(child: Text('Nenhum card encontrado.'))
                  : ListView.builder(
                      itemCount: visiveis.length,
                      itemBuilder: (_, idx) {
                        final i = visiveis[idx];
                        return CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _marcados.contains(i.id),
                          onChanged: (v) => setState(() {
                            if (v == true) {
                              _marcados.add(i.id);
                            } else {
                              _marcados.remove(i.id);
                            }
                          }),
                          title: Text(
                            i.frente.isEmpty ? '(sem texto)' : i.frente,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            [
                              if (_deckFiltro == null)
                                _nomeDeck[i.deckId] ?? 'Baralho',
                              if (i.suspenso) 'suspenso',
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          onPressed: _marcados.isEmpty
              ? null
              : () =>
                    Navigator.pop(context, widget.resultado.apenas(_marcados)),
          child: Text('Importar (${_marcados.length})'),
        ),
      ],
    );
  }
}

class _Item {
  const _Item({
    required this.id,
    required this.deckId,
    required this.frente,
    required this.verso,
    required this.suspenso,
  });
  final String id;
  final String deckId;
  final String frente;
  final String verso;
  final bool suspenso;
}

/// Escolha pesquisavel de um baralho do AnkiDroid.
Future<BaralhoAnkiDroid?> escolherBaralhoAnkiDroid(
  BuildContext context,
  List<BaralhoAnkiDroid> baralhos,
) {
  return showDialog<BaralhoAnkiDroid>(
    context: context,
    builder: (_) => _DialogoBaralhos(baralhos: baralhos),
  );
}

class _DialogoBaralhos extends StatefulWidget {
  const _DialogoBaralhos({required this.baralhos});
  final List<BaralhoAnkiDroid> baralhos;

  @override
  State<_DialogoBaralhos> createState() => _DialogoBaralhosState();
}

class _DialogoBaralhosState extends State<_DialogoBaralhos> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final lista = [
      for (final b in widget.baralhos)
        if (q.isEmpty || b.nome.toLowerCase().contains(q)) b,
    ];
    return AlertDialog(
      title: const Text('Baralho do AnkiDroid'),
      content: SizedBox(
        width: 480,
        height: MediaQuery.sizeOf(context).height * 0.55,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              onChanged: (v) => setState(() => _q = v.trim()),
              decoration: const InputDecoration(
                hintText: 'Buscar baralho...',
                prefixIcon: Icon(Icons.search),
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: lista.isEmpty
                  ? const Center(child: Text('Nenhum baralho encontrado.'))
                  : ListView.builder(
                      itemCount: lista.length,
                      itemBuilder: (_, i) {
                        final b = lista[i];
                        // Com busca ativa mostra o caminho completo.
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.only(
                            left: q.isEmpty ? 16.0 * b.nivel : 0,
                          ),
                          leading: const Icon(Icons.folder_outlined),
                          title: Text(
                            q.isEmpty ? b.caminho.last : b.caminho.join(' › '),
                          ),
                          onTap: () => Navigator.pop(context, b),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }
}

import '../app_theme.dart';
import 'dart:convert';
import 'package:file_selector/file_selector.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../db/app_storage.dart';
import '../flashcards_srs.dart' as srs;
import '../anki/apkg_export.dart';
import '../servicos/compartilhar_arquivo.dart';
import '../anki/apkg_import.dart';
import '../anki/apkg_leitor.dart' show LimitesApkg, RevisaoAnki;
import '../anki/importador_anki.dart';
import '../ankidroid/importar_do_ankidroid.dart';
import '../widgets/selecao_importacao_anki.dart';
import 'tela_estudo_flashcards.dart';
import 'tela_novo_flashcard.dart';
import 'tela_gerenciar_flashcards.dart';
import '../log_utils.dart';
import '../srs/revlog.dart';
import '../srs/srs_config.dart';
import 'tela_configuracoes_srs.dart';
import '../ankidroid/ankidroid_gateway.dart';
import '../ankidroid/ankidroid_sync_service.dart';
import 'tela_revisao_ankidroid.dart';
import '../desktop/componentes_desktop.dart';
import '../desktop/layout_desktop.dart';

part 'tela_flashcards_desktop.dart';
part 'tela_flashcards_importacao.dart';
part 'tela_flashcards_anki.dart';

class _DeckNode {
  final Map<String, dynamic> deck;
  final List<_DeckNode> filhos = [];
  int cardsDirectos = 0;
  int cardsTotal = 0;
  int cardsPendentes = 0;

  _DeckNode(this.deck);

  String get id => deck['id'].toString();
  String get nome => (deck['nome'] ?? deck['name'] ?? 'Baralho').toString();
  bool get noAnkiDroid => AnkiDroidSyncService.deckNoAnkiDroid(deck);
  int? get ankiDeckId => (deck['ankidroidDeckId'] as num?)?.toInt();
}

class TelaFlashcardsMobile extends StatefulWidget {
  final Map<String, dynamic> concurso;

  const TelaFlashcardsMobile({super.key, required this.concurso});

  @override
  State<TelaFlashcardsMobile> createState() => _TelaFlashcardsMobileState();
}

class _TelaFlashcardsMobileState extends State<TelaFlashcardsMobile> {
  bool _carregando = true;
  List<Map<String, dynamic>> _decks = [];
  List<Map<String, dynamic>> _cards = [];
  List<_DeckNode> _arvore = [];
  srs.FlashcardStats? _stats;
  AnkiDroidSyncService? _anki;
  AnkiDroidStatus _ankiStatus = AnkiDroidStatus.indisponivel;
  Map<String, AnkiDroidContagem> _ankiContagens = const {};

  @override
  void initState() {
    super.initState();
    AnkiDroidSyncService.alteracoes.addListener(_ankiMudou);
    _carregar(sincronizarAnki: true);
  }

  @override
  void dispose() {
    AnkiDroidSyncService.alteracoes.removeListener(_ankiMudou);
    super.dispose();
  }

  void _ankiMudou() {
    if (mounted) _atualizarAnki();
  }

  Future<AnkiDroidSyncService> _servicoAnki() async =>
      _anki ??= AnkiDroidSyncService(storage: await AppStorage.getInstance());

  Future<void> _atualizarAnki() async {
    final s = await _servicoAnki();
    final st = await s.status();
    final c = await s.contagens(_decks);
    if (!mounted) return;
    setState(() {
      _ankiStatus = st;
      _ankiContagens = c;
    });
  }

  Future<List<Map<String, dynamic>>> _lerLista(
    AppStorage prefs,
    String chave,
  ) async {
    final json = prefs.getString(chave);
    if (json == null || json.isEmpty) return [];
    try {
      final decoded = jsonDecode(json);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (e) {
      // Coleção salva em formato antigo/corrompido: trata como vazia — a
      // tela de flashcards simplesmente fica sem essa fonte de dados.
      logErroTratado('TelaFlashcardsMobile._lerLista', e);
    }
    return [];
  }

  Future<void> _carregar({bool sincronizarAnki = false}) async {
    setState(() => _carregando = true);
    final prefs = await AppStorage.getInstance();
    final idConcurso = widget.concurso['id'].toString();

    final todosDecks = await _lerLista(prefs, 'ct_flashcard_decks');
    final todosCards = await _lerLista(prefs, 'ct_flashcards');
    final todoLog = await _lerLista(prefs, 'ct_flashcard_log');

    final decks = todosDecks
        .where((d) => (d['concursoId'] ?? '').toString() == idConcurso)
        .toList();
    final cards = todosCards
        .where((c) => (c['concursoId'] ?? '').toString() == idConcurso)
        .toList();
    final log = todoLog
        .where((l) => (l['concursoId'] ?? '').toString() == idConcurso)
        .toList();

    setState(() {
      _decks = decks;
      _cards = cards;
      _arvore = _construirArvore(decks, cards);
      _stats = srs.calcStats(cards, decks, log);
      _carregando = false;
    });
    await _atualizarAnki();
    if (sincronizarAnki) await _sincronizarAnki();
  }

  List<_DeckNode> _construirArvore(
    List<Map<String, dynamic>> decks,
    List<Map<String, dynamic>> cards,
  ) {
    final porId = <String, _DeckNode>{};
    for (final d in decks) {
      porId[d['id'].toString()] = _DeckNode(d);
    }
    for (final c in cards) {
      final node = porId[(c['deckId'] ?? '').toString()];
      if (node == null) continue;
      node.cardsDirectos += 1;
      node.cardsTotal += 1;
      if (srs.isDue(c)) node.cardsPendentes += 1;
    }
    final raizes = <_DeckNode>[];
    for (final d in decks) {
      final node = porId[d['id'].toString()]!;
      final parentId = d['parentId']?.toString();
      final pai = parentId != null && parentId.isNotEmpty
          ? porId[parentId]
          : null;
      if (pai != null) {
        pai.filhos.add(node);
      } else {
        raizes.add(node);
      }
    }
    void somar(_DeckNode node) {
      for (final filho in node.filhos) {
        somar(filho);
        node.cardsTotal += filho.cardsTotal;
        node.cardsPendentes += filho.cardsPendentes;
      }
    }

    for (final r in raizes) {
      somar(r);
    }
    int ordemDe(_DeckNode n) =>
        int.tryParse(
          n.deck['ordem']?.toString() ?? n.deck['order']?.toString() ?? '0',
        ) ??
        0;
    void ordenar(List<_DeckNode> nodes) {
      nodes.sort((a, b) {
        final oa = ordemDe(a);
        final ob = ordemDe(b);
        if (oa != ob) return oa.compareTo(ob);
        return a.nome.compareTo(b.nome);
      });
      for (final n in nodes) {
        ordenar(n.filhos);
      }
    }

    ordenar(raizes);
    return raizes;
  }

  Set<String> _idsComDescendentes(_DeckNode node) {
    final ids = <String>{node.id};
    void coletar(_DeckNode n) {
      for (final f in n.filhos) {
        ids.add(f.id);
        coletar(f);
      }
    }

    coletar(node);
    return ids;
  }

  Future<void> _abrirNovoCard({String? deckIdInicial}) async {
    final resultado = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TelaNovoFlashcard(
          concursoId: widget.concurso['id'].toString(),
          decks: _decks,
          deckIdInicial: deckIdInicial,
        ),
      ),
    );
    if (resultado == true) await _carregar(sincronizarAnki: true);
  }

  Future<void> _abrirGerenciarBaralho(_DeckNode node) async {
    final resultado = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            TelaGerenciarFlashcards(deckId: node.id, nomeBaralho: node.nome),
      ),
    );
    if (resultado == true) await _carregar();
  }

  Future<void> _estudar({_DeckNode? deckNode, required String escopo}) async {
    final idsAlvo = deckNode != null
        ? _idsComDescendentes(deckNode)
        : _decks.map((d) => d['id'].toString()).toSet();

    List<Map<String, dynamic>> cardsParaEstudo = _cards
        .where((c) => idsAlvo.contains((c['deckId'] ?? '').toString()))
        .where(
          (c) => c['suspended'] != true,
        ) // cards suspensos nunca entram numa sessão de estudo
        .where(
          (c) => c['estudoExterno'] == null,
        ) // baralhos no AnkiDroid são revisados por lá
        .where((c) {
          if (escopo == 'all') return true;
          if (escopo == 'new') {
            final hojeKey = DateTime.now().toIso8601String().substring(0, 10);
            return (c['createdAt']?.toString() ?? '').startsWith(hojeKey);
          }
          return srs.isDue(c);
        })
        .toList();

    cardsParaEstudo.sort((a, b) {
      final dueA = srs.isDue(a);
      final dueB = srs.isDue(b);
      if (dueA != dueB) return dueA ? -1 : 1;
      return (a['createdAt']?.toString() ?? '').compareTo(
        b['createdAt']?.toString() ?? '',
      );
    });

    if (cardsParaEstudo.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              escopo == 'all'
                  ? 'Nenhum card encontrado.'
                  : escopo == 'new'
                  ? 'Nenhum card novo hoje.'
                  : 'Nenhum card pendente encontrado.',
            ),
          ),
        );
      }
      return;
    }

    final resultado = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TelaEstudoFlashcards(
          concursoId: widget.concurso['id'].toString(),
          cards: cardsParaEstudo,
          titulo: deckNode?.nome ?? 'Todos os flashcards',
        ),
      ),
    );
    if (resultado == true) {
      await _carregar(sincronizarAnki: true);
    }
  }

  // ── IMPORTAÇÃO COM FILE_SELECTOR ────────────────────────────────────

  void _mostrarErro(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: context.cores.erro,
        duration: const Duration(seconds: 8),
      ),
    );
  }

  Widget _cartaoEstatistica(
    String titulo,
    String valor,
    Color cor,
    IconData icone,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cor.withValues(alpha: 0.25)),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(icone, size: 16, color: cor),
              const Spacer(),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            valor,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: cor,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            titulo.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              color: cor.withValues(alpha: 0.85),
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirGradeEstatisticas() {
    final s = _stats;
    if (s == null) return const SizedBox.shrink();
    return GridView.count(
      crossAxisCount: 2,
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: usarLayoutDesktop() ? 1.3 : 1.6,
      children: [
        _cartaoEstatistica(
          'Total de cards',
          '${s.totalCards}',
          context.cores.marca,
          Icons.style_outlined,
        ),
        _cartaoEstatistica(
          'Para revisar',
          '${s.due}',
          context.cores.erro,
          Icons.schedule,
        ),
        _cartaoEstatistica(
          'Novos hoje',
          '${s.newToday}',
          context.cores.marca,
          Icons.fiber_new_outlined,
        ),
        _cartaoEstatistica(
          'Sequência',
          '${s.streak} dia(s)',
          context.cores.alerta,
          Icons.local_fire_department_outlined,
        ),
      ],
    );
  }

  Widget _trailingBaralho(_DeckNode node, String tooltipEstudar) {
    final integracao = _ankiStatus.suportado;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (node.noAnkiDroid)
          IconButton(
            icon: const Icon(Icons.play_circle_fill, color: Color(0xFF2980b9)),
            tooltip: 'Revisar (agendado pelo AnkiDroid)',
            onPressed: () => _revisarNoAnkiDroid(node),
          )
        else if (node.cardsTotal > 0)
          IconButton(
            icon: Icon(Icons.play_circle_fill, color: context.cores.sucesso),
            tooltip: tooltipEstudar,
            onPressed: () => _estudar(deckNode: node, escopo: 'due'),
          ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert, size: 20),
          onSelected: (opcao) {
            if (opcao == 'novo_card') _abrirNovoCard(deckIdInicial: node.id);
            if (opcao == 'gerenciar') _abrirGerenciarBaralho(node);
            if (opcao == 'para_ankidroid') _moverParaAnkiDroid(node);
            if (opcao == 'para_app') _voltarParaApp(node);
            if (opcao == 'exportar_apkg') _exportarApkg(node);
            if (opcao == 'abrir_ankidroid') {
              _servicoAnki().then((s) => s.gateway.abrirAnkiDroid());
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'novo_card',
              child: Text('Novo card neste baralho'),
            ),
            const PopupMenuItem(
              value: 'gerenciar',
              child: Text('Gerenciar cards'),
            ),
            if (node.cardsTotal > 0)
              const PopupMenuItem(
                value: 'exportar_apkg',
                child: Text('Exportar para o Anki (.apkg)'),
              ),
            if (integracao && !node.noAnkiDroid)
              const PopupMenuItem(
                value: 'para_ankidroid',
                child: Text('Estudar no AnkiDroid'),
              ),
            if (node.noAnkiDroid) ...[
              const PopupMenuItem(
                value: 'abrir_ankidroid',
                child: Text('Abrir o AnkiDroid'),
              ),
              const PopupMenuItem(
                value: 'para_app',
                child: Text('Voltar a estudar no app'),
              ),
            ],
          ],
        ),
      ],
    );
  }

  String _subtitulo(_DeckNode node) {
    if (!node.noAnkiDroid) {
      return '${node.cardsTotal} card(s) • ${node.cardsPendentes} pendente(s)';
    }
    final c = _ankiContagens[node.id];
    final hoje = c == null
        ? (_ankiStatus.pronto ? '' : ' • AnkiDroid indisponível')
        : ' • hoje: ${c.novos} novo(s), ${c.aprendendo} aprendendo, ${c.revisao} revisão';
    return 'No AnkiDroid • ${node.cardsTotal} card(s)$hoje';
  }

  Widget? _iconeModo(_DeckNode node) => node.noAnkiDroid
      ? const Tooltip(
          message: 'Estudado no AnkiDroid',
          child: Icon(Icons.sync_alt, size: 16, color: Color(0xFF2980b9)),
        )
      : null;

  Widget _construirNo(_DeckNode node, {int profundidade = 0}) {
    final temFilhos = node.filhos.isNotEmpty;
    final linha = ListTile(
      contentPadding: EdgeInsets.only(left: 16.0 + profundidade * 16, right: 8),
      leading: Icon(
        temFilhos ? Icons.folder_outlined : Icons.style_outlined,
        size: 20,
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              node.nome,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
          if (_iconeModo(node) case final icone?) ...[
            const SizedBox(width: 6),
            icone,
          ],
        ],
      ),
      subtitle: Text(_subtitulo(node), style: const TextStyle(fontSize: 11)),
      trailing: _trailingBaralho(node, 'Estudar este baralho'),
    );

    if (!temFilhos) return linha;

    return ExpansionTile(
      tilePadding: EdgeInsets.only(left: 16.0 + profundidade * 16, right: 8),
      leading: const Icon(Icons.folder_outlined, size: 20),
      title: Row(
        children: [
          Flexible(
            child: Text(
              node.nome,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
          if (_iconeModo(node) case final icone?) ...[
            const SizedBox(width: 6),
            icone,
          ],
        ],
      ),
      subtitle: Text(_subtitulo(node), style: const TextStyle(fontSize: 11)),
      trailing: _trailingBaralho(
        node,
        'Estudar este baralho (com sub-baralhos)',
      ),
      children: node.filhos
          .map((f) => _construirNo(f, profundidade: profundidade + 1))
          .toList(),
    );
  }

  List<Widget> _listaDeBaralhos() => [
    const Text(
      'BARALHOS',
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: Colors.grey,
      ),
    ),
    const SizedBox(height: 8),
    if (_arvore.isEmpty)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Text(
            usarLayoutDesktop()
                ? 'Nenhum baralho neste concurso.\nUse "Novo card" ou importe um arquivo.'
                : 'Nenhum baralho de flashcards encontrado para este concurso.\nCrie e sincronize pelo desktop.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.grey),
          ),
        ),
      )
    else
      Card(
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Column(children: _arvore.map((n) => _construirNo(n)).toList()),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final nomeConcurso =
        widget.concurso['nome'] ?? widget.concurso['titulo'] ?? 'Flashcards';
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Flashcards — $nomeConcurso',
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune),
            tooltip: 'Repetição espaçada (FSRS/SM-2)',
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => TelaConfiguracoesSrs(
                    concursoId: widget.concurso['id']?.toString(),
                  ),
                ),
              );
              await _carregar();
            },
          ),
          IconButton(
            icon: const Icon(Icons.add_card_outlined),
            tooltip: 'Novo card',
            onPressed: () => _abrirNovoCard(),
          ),
          IconButton(
            icon: const Icon(Icons.file_upload_outlined),
            tooltip: 'Importar JSON, CSV ou .apkg',
            onPressed: _abrirMenuImportacao,
          ),
        ],
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : usarLayoutDesktop()
          ? _corpoDesktop(context)
          : RefreshIndicator(
              onRefresh: _carregar,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _construirGradeEstatisticas(),
                  const SizedBox(height: 24),
                  ..._listaDeBaralhos(),
                  const SizedBox(height: 80),
                ],
              ),
            ),
      floatingActionButton: usarLayoutDesktop()
          ? null
          : FloatingActionButton.extended(
              heroTag: null,
              onPressed: () => _estudar(deckNode: null, escopo: 'due'),
              icon: const Icon(Icons.style),
              label: const Text('Revisar pendentes'),
              backgroundColor: context.cores.sucesso,
              foregroundColor: Colors.white,
            ),
    );
  }
}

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

  /// Envia pendentes ao AnkiDroid sem travar a tela.
  Future<void> _sincronizarAnki() async {
    if (!_decks.any(AnkiDroidSyncService.deckNoAnkiDroid)) return;
    try {
      final s = await _servicoAnki();
      final r = await s.sincronizar();
      if (r.enviados > 0 || r.vinculados > 0) await _carregar();
    } catch (e) {
      logErroTratado('TelaFlashcardsMobile._sincronizarAnki', e);
    }
  }

  Future<void> _moverParaAnkiDroid(_DeckNode node) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Estudar no AnkiDroid'),
        content: Text(
          'Os cards de "${node.nome}"${node.filhos.isEmpty ? '' : ' e dos sub-baralhos'} '
          'serão enviados ao AnkiDroid, que passa a agendar as revisões.\n\n'
          'Cards novos neste baralho (inclusive do caderno de erros) também vão '
          'para lá. Você pode revisar pelo AnkiDroid ou por aqui.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Enviar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(content: Text('Enviando ao AnkiDroid…')),
    );
    String msg;
    try {
      final r = await (await _servicoAnki()).moverParaAnkiDroid(node.id);
      msg = r.resumo;
    } on AnkiDroidException catch (e) {
      msg = e.codigo == 'not_installed'
          ? 'Instale o AnkiDroid neste aparelho para usar a integração.'
          : e.semPermissao
          ? 'Sem permissão para acessar o AnkiDroid. Autorize o Cronos Edital '
                'e confira, no AnkiDroid, Configurações › Avançado › '
                '"Habilitar acesso de outros apps" (AnkiDroid API).'
          : 'O AnkiDroid não respondeu: ${e.mensagem}';
    }
    await _carregar();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(msg), duration: const Duration(seconds: 6)),
      );
  }

  Future<void> _voltarParaApp(_DeckNode node) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Voltar a estudar no app'),
        content: const Text(
          'Os cards voltam ao agendamento que tinham no Cronos Edital antes de '
          'ir para o AnkiDroid. O progresso feito no AnkiDroid não é trazido '
          '(o AnkiDroid não compartilha o histórico com outros apps).\n\n'
          'Nada é apagado no AnkiDroid.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Voltar ao app'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await (await _servicoAnki()).voltarParaApp(node.id);
    await _carregar();
  }

  Future<void> _revisarNoAnkiDroid(_DeckNode node) async {
    final id = node.ankiDeckId;
    if (id == null) {
      await _sincronizarAnki();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Baralho ainda não chegou ao AnkiDroid.'),
          ),
        );
      }
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            TelaRevisaoAnkiDroid(ankiDeckId: id, nomeBaralho: node.nome),
      ),
    );
    await _atualizarAnki();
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

  Future<void> _abrirMenuImportacao() async {
    final opcao = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.data_object),
              title: const Text('Importar JSON'),
              subtitle: const Text('Lista de cards ou baralhos com cards'),
              onTap: () => Navigator.pop(context, 'json'),
            ),
            ListTile(
              leading: const Icon(Icons.table_rows_outlined),
              title: const Text('Importar CSV'),
              subtitle: const Text('Duas colunas: frente, verso'),
              onTap: () => Navigator.pop(context, 'csv'),
            ),
            ListTile(
              leading: const Icon(Icons.school_outlined),
              title: const Text('Importar do Anki (.apkg, .colpkg ou .zip)'),
              subtitle: const Text(
                'Exportado pelo Anki Desktop/AnkiDroid — se .apkg não aparecer no seletor, renomeie para .zip',
              ),
              onTap: () => Navigator.pop(context, 'apkg'),
            ),
            if (_ankiStatus.suportado)
              ListTile(
                leading: const Icon(Icons.phone_android),
                title: const Text('Importar do AnkiDroid'),
                subtitle: const Text(
                  'Direto do AnkiDroid instalado: escolha um baralho (texto, tags e agendamento; sem imagens/áudio)',
                ),
                onTap: () => Navigator.pop(context, 'ankidroid'),
              ),
          ],
        ),
      ),
    );
    if (opcao == 'json') await _importarArquivo(tipo: 'json');
    if (opcao == 'csv') await _importarArquivo(tipo: 'csv');
    if (opcao == 'apkg') await _importarApkg();
    if (opcao == 'ankidroid') await _importarDoAnkiDroid();
  }

  Future<void> _importarArquivo({required String tipo}) async {
    try {
      final XTypeGroup typeGroup = XTypeGroup(
        label: 'Arquivos $tipo',
        extensions: [tipo],
      );

      final XFile? arquivo = await openFile(acceptedTypeGroups: [typeGroup]);
      if (arquivo == null) return;

      final texto = await arquivo.readAsString();

      final Map<String, List<Map<String, String>>> porBaralho = tipo == 'json'
          ? _interpretarJSON(texto)
          : _interpretarCSV(texto);

      final totalCards = porBaralho.values.fold<int>(
        0,
        (acc, l) => acc + l.length,
      );
      if (totalCards == 0) {
        _mostrarErro('Nenhum card encontrado nesse arquivo.');
        return;
      }

      if (!mounted) return;
      final confirmar = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Confirmar importação'),
          content: Text(
            '${porBaralho.length} baralho(s), $totalCards card(s) encontrados em "${arquivo.name}".\n\n'
            'Serão criados como novos baralhos/cards neste concurso, com as mesmas métricas de repetição espaçada do desktop.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Importar'),
            ),
          ],
        ),
      );
      if (confirmar != true) return;

      await _salvarImportacao(porBaralho);
      await _carregar(sincronizarAnki: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$totalCards card(s) importado(s) com sucesso!'),
          ),
        );
      }
    } catch (e) {
      // Usuário já vê a mensagem de erro via `_mostrarErro`; loga também
      // para investigar falhas recorrentes na importação JSON/CSV.
      logErroTratado('TelaFlashcardsMobile._importar', e);
      _mostrarErro('Erro ao importar: $e');
    }
  }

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

  /// Exporta o baralho (com subbaralhos, agendamento, histórico e mídia)
  /// num .apkg que o Anki desktop, AnkiDroid e AnkiMobile importam.
  Future<void> _exportarApkg(_DeckNode node) async {
    final ids = <String>{};
    void coletar(_DeckNode n) {
      ids.add(n.id);
      n.filhos.forEach(coletar);
    }

    coletar(node);
    final cards = _cards
        .where((c) => ids.contains(c['deckId']?.toString()))
        .toList();
    if (cards.isEmpty) {
      _mostrarErro('Esse baralho não tem cards para exportar.');
      return;
    }
    try {
      final prefs = await AppStorage.getInstance();
      final idsCards = {for (final c in cards) c['id']?.toString()};
      final log = (await _lerLista(
        prefs,
        'ct_flashcard_log',
      )).where((l) => idsCards.contains(l['cardId']?.toString())).toList();
      final bytes = await ExportadorAnki().exportar(
        decks: _decks,
        cards: cards,
        log: log,
        nomeConcurso: (widget.concurso['nome'] ?? 'Concurso').toString(),
      );
      final nome =
          '${node.nome.replaceAll(RegExp(r'[^\w\-À-ÿ ]'), '').trim().replaceAll(' ', '_')}.apkg';
      final ok = await entregarBytesGerados(
        nome: nome.length > 5 ? nome : 'cronos_edital.apkg',
        bytes: bytes,
        mimeType: 'application/apkg',
        assunto: 'Baralho ${node.nome} (Cronos Edital)',
      );
      if (ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${cards.length} card(s) exportado(s) para o Anki.'),
          ),
        );
      }
    } catch (e) {
      logErroTratado('TelaFlashcardsMobile._exportarApkg', e);
      _mostrarErro('Não foi possível exportar o baralho: $e');
    }
  }

  /// Importa um baralho direto do AnkiDroid instalado (API de conteúdo).
  Future<void> _importarDoAnkiDroid() async {
    final servico = await _servicoAnki();
    final gw = servico.gateway;
    try {
      var st = await gw.status();
      if (!st.instalado) {
        _mostrarErro('Instale o AnkiDroid neste aparelho para importar dele.');
        return;
      }
      if (!st.permissao && !await gw.pedirPermissao()) {
        _mostrarErro(
          'Sem permissão para ler o AnkiDroid. Autorize o Cronos Edital e '
          'confira, no AnkiDroid, Configurações › Avançado › "Habilitar '
          'acesso de outros apps" (AnkiDroid API).',
        );
        return;
      }
      final baralhos = baralhosImportaveis([
        for (final (id, nome) in await gw.listarBaralhos())
          BaralhoAnkiDroid(id, nome),
      ]);
      if (!mounted) return;
      if (baralhos.isEmpty) {
        _mostrarErro('Nenhum baralho encontrado no AnkiDroid.');
        return;
      }
      final escolhido = await showDialog<BaralhoAnkiDroid>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Baralho do AnkiDroid'),
          children: [
            for (final b in baralhos)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, b),
                child: Padding(
                  padding: EdgeInsets.only(left: 16.0 * b.nivel),
                  child: Text(b.caminho.last),
                ),
              ),
          ],
        ),
      );
      if (escolhido == null || !mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const AlertDialog(
          content: Row(
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 16),
              Expanded(child: Text('Lendo o baralho no AnkiDroid...')),
            ],
          ),
        ),
      );
      ImportacaoAnki resultado;
      final importador = ImportadorAnki(
        storage: await AppStorage.getInstance(),
      );
      try {
        final raw = await gw.lerBaralho(escolhido.id);
        resultado = importador.prepararColecao(
          colecaoDoAnkiDroid(raw),
          concursoId: widget.concurso['id'].toString(),
          nomePadrao: escolhido.caminho.last,
        );
      } finally {
        if (mounted) Navigator.of(context).pop();
      }
      if (resultado.cardsNovos.isEmpty) {
        _mostrarErro(
          resultado.duplicados > 0
              ? 'Todos os ${resultado.duplicados} card(s) desse baralho já foram importados.'
              : 'Nenhum card com conteúdo foi encontrado nesse baralho.',
        );
        return;
      }
      if (!mounted) return;
      final confirmar = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Importar do AnkiDroid'),
          content: SingleChildScrollView(
            child: Text(resumoImportacaoAnki(resultado, escolhido.nome)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Importar'),
            ),
          ],
        ),
      );
      if (confirmar != true) return;
      await importador.gravar(resultado);
      await _carregar();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${resultado.cardsNovos.length} card(s) importado(s) do AnkiDroid.',
            ),
          ),
        );
      }
    } on AnkiDroidException catch (e) {
      logErroTratado('TelaFlashcardsMobile._importarDoAnkiDroid', e);
      _mostrarErro(
        e.semPermissao
            ? 'O AnkiDroid negou o acesso. Ative "Habilitar acesso de outros apps" nas configurações avançadas dele.'
            : 'O AnkiDroid não respondeu: ${e.mensagem}',
      );
    } catch (e) {
      logErroTratado('TelaFlashcardsMobile._importarDoAnkiDroid', e);
      _mostrarErro('Erro ao importar do AnkiDroid: $e');
    }
  }

  Future<void> _importarApkg() async {
    var dialogAberto = false;
    void fecharDialogo() {
      if (mounted && dialogAberto && Navigator.canPop(context)) {
        Navigator.pop(context);
      }
      dialogAberto = false;
    }

    try {
      // file_picker devolve um handle (Android: caminho; web: blob) e só lê
      // os bytes depois da checagem de tamanho — evita OOM com pacotes grandes.
      final arquivo = await FilePicker.pickFile();
      if (arquivo == null) return;
      final tamanho = await arquivo.length();
      if (tamanho != null && tamanho > LimitesApkg.tamanhoMaximoArquivo) {
        _mostrarErro('O arquivo do Anki excede o limite de 300 MB.');
        return;
      }
      if (mounted) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => const AlertDialog(
            content: Row(
              children: [
                CircularProgressIndicator(),
                SizedBox(width: 16),
                Expanded(child: Text('Lendo o pacote do Anki...')),
              ],
            ),
          ),
        );
        dialogAberto = true;
      }
      final storage = await AppStorage.getInstance();
      final importador = ImportadorAnki(storage: storage);
      ImportacaoAnki resultado;
      try {
        final bytes = await arquivo.readAsBytes();
        resultado = await importador.preparar(
          bytes,
          concursoId: widget.concurso['id'].toString(),
          nomeArquivo: arquivo.name,
        );
      } finally {
        fecharDialogo();
      }

      if (resultado.cardsNovos.isEmpty) {
        _mostrarErro(
          resultado.duplicados > 0
              ? 'Todos os ${resultado.duplicados} card(s) deste pacote já foram importados.'
              : 'Nenhum card com conteúdo foi encontrado nesse pacote.',
        );
        return;
      }
      if (!mounted) return;
      final confirmar = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Importar do Anki'),
          content: SingleChildScrollView(
            child: Text(resumoImportacaoAnki(resultado, arquivo.name)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Importar'),
            ),
          ],
        ),
      );
      if (confirmar != true) return;
      await importador.gravar(resultado);
      await _carregar(sincronizarAnki: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${resultado.cardsNovos.length} card(s) importado(s) do Anki.',
            ),
          ),
        );
      }
    } catch (e) {
      logErroTratado('TelaFlashcardsMobile._importarApkg', e);
      fecharDialogo();
      _mostrarErro(
        e is FormatException ? e.message : 'Erro ao importar do Anki: $e',
      );
    }
  }

  Map<String, List<Map<String, String>>> _interpretarJSON(String texto) {
    final resultado = <String, List<Map<String, String>>>{};

    String? frenteDe(Map m) =>
        (m['front'] ?? m['frente'] ?? m['pergunta'] ?? m['question'])
            ?.toString();
    String? versoDe(Map m) =>
        (m['back'] ?? m['verso'] ?? m['resposta'] ?? m['answer'])?.toString();

    void adicionar(String baralho, dynamic item) {
      if (item is! Map) return;
      final frente = frenteDe(item);
      final verso = versoDe(item);
      if (frente == null || frente.trim().isEmpty) return;
      resultado.putIfAbsent(baralho, () => []).add({
        'front': frente.trim(),
        'back': (verso ?? '').trim(),
      });
    }

    final decodificado = jsonDecode(texto);

    if (decodificado is List) {
      for (final item in decodificado) {
        adicionar('Importado', item);
      }
    } else if (decodificado is Map) {
      if (decodificado['baralhos'] is List) {
        for (final baralho in decodificado['baralhos'] as List) {
          if (baralho is! Map) continue;
          final nome = (baralho['nome'] ?? baralho['name'] ?? 'Importado')
              .toString();
          final cardsList = baralho['cards'] ?? baralho['flashcards'] ?? [];
          if (cardsList is List) {
            for (final item in cardsList) {
              adicionar(nome, item);
            }
          }
        }
      } else if (decodificado['cards'] is List ||
          decodificado['flashcards'] is List) {
        final lista =
            (decodificado['cards'] ?? decodificado['flashcards']) as List;
        final nome =
            (decodificado['nome'] ?? decodificado['name'] ?? 'Importado')
                .toString();
        for (final item in lista) {
          adicionar(nome, item);
        }
      } else {
        for (final entry in decodificado.entries) {
          if (entry.value is List) {
            for (final item in entry.value as List) {
              adicionar(entry.key.toString(), item);
            }
          }
        }
      }
    }

    return resultado;
  }

  Map<String, List<Map<String, String>>> _interpretarCSV(String texto) {
    final linhas = texto
        .split(RegExp(r'\r\n|\r|\n'))
        .where((l) => l.trim().isNotEmpty)
        .toList();
    final cards = <Map<String, String>>[];

    List<String> dividirLinha(String linha) {
      final separador = linha.contains(';') && !linha.contains(',') ? ';' : ',';
      final regex = RegExp('(?:^|$separador)("(?:[^"]|"")*"|[^$separador]*)');
      final campos = <String>[];
      for (final m in regex.allMatches(linha)) {
        var valor = m.group(1) ?? '';
        if (valor.startsWith('"') && valor.endsWith('"') && valor.length >= 2) {
          valor = valor.substring(1, valor.length - 1).replaceAll('""', '"');
        }
        campos.add(valor);
      }
      return campos;
    }

    for (int i = 0; i < linhas.length; i++) {
      final campos = dividirLinha(linhas[i]);
      if (campos.length < 2) continue;
      final frente = campos[0].trim();
      final verso = campos[1].trim();
      if (i == 0) {
        final frenteLower = frente.toLowerCase();
        final possiveisCabecalhos = ['frente', 'front', 'pergunta', 'question'];
        if (possiveisCabecalhos.contains(frenteLower)) continue;
      }
      if (frente.isEmpty) continue;
      cards.add({'front': frente, 'back': verso});
    }

    return cards.isEmpty ? {} : {'Importado': cards};
  }

  Future<void> _salvarImportacao(
    Map<String, List<Map<String, String>>> porBaralho, {
    Map<String, List<RevisaoAnki>> revlogAnki = const {},
  }) async {
    final prefs = await AppStorage.getInstance();
    final idConcurso = widget.concurso['id'].toString();

    Future<List<dynamic>> ler(String chave) async {
      final json = prefs.getString(chave);
      if (json == null || json.isEmpty) return [];
      try {
        final decoded = jsonDecode(json);
        return decoded is List ? decoded : [];
      } catch (e) {
        // Coleção salva em formato antigo/corrompido: trata como vazia — a
        // importação segue em frente criando os decks/cards do zero.
        logErroTratado('TelaFlashcardsMobile._salvarImportacao.ler', e);
        return [];
      }
    }

    final decksAtuais = await ler('ct_flashcard_decks');
    final cardsAtuais = await ler('ct_flashcards');
    final logImportado = <Map<String, dynamic>>[];

    int contadorDeck = 0;
    int contadorCard = 0;
    final agora = DateTime.now();

    for (final entry in porBaralho.entries) {
      contadorDeck += 1;
      final deckId = 'deck_${agora.microsecondsSinceEpoch}_$contadorDeck';
      decksAtuais.add({
        'id': deckId,
        'concursoId': idConcurso,
        'nome': entry.key,
        'parentId': null,
        'order': decksAtuais.length,
      });

      for (final card in entry.value) {
        contadorCard += 1;
        final novo = <String, dynamic>{
          'id': 'card_${agora.microsecondsSinceEpoch}_$contadorCard',
          'concursoId': idConcurso,
          'deckId': deckId,
          'type': 'flip',
          'front': card['front'],
          'back': card['back'],
          'createdAt': agora.toIso8601String(),
          'srs': srs.initSrs(),
        };
        final historico = revlogAnki[card['ankiCid']];
        if (historico != null && historico.isNotEmpty) {
          final aplicado = aplicarHistoricoImportado(
            card: novo,
            historico: [
              for (final h in historico) (rating: h.rating, quando: h.quando),
            ],
            config: SrsConfig.atual.value,
            concursoId: idConcurso,
          );
          novo['srs'] = aplicado.srs;
          logImportado.addAll(aplicado.log);
        }
        cardsAtuais.add(novo);
      }
    }

    final decksAnteriores = prefs.getString('ct_flashcard_decks');
    final cardsAnteriores = prefs.getString('ct_flashcards');
    try {
      await prefs.setString('ct_flashcard_decks', jsonEncode(decksAtuais));
      await prefs.setString('ct_flashcards', jsonEncode(cardsAtuais));
      if (logImportado.isNotEmpty) {
        final logAtual = await ler('ct_flashcard_log');
        await prefs.setString(
          'ct_flashcard_log',
          jsonEncode([...logAtual, ...logImportado]),
        );
      }
    } catch (e) {
      // Se a segunda gravação falhar, restaura o primeiro JSON para não
      // deixar decks e cards em estados diferentes.
      try {
        if (decksAnteriores == null) {
          await prefs.remove('ct_flashcard_decks');
        } else {
          await prefs.setString('ct_flashcard_decks', decksAnteriores);
        }
        if (cardsAnteriores == null) {
          await prefs.remove('ct_flashcards');
        } else {
          await prefs.setString('ct_flashcards', cardsAnteriores);
        }
      } catch (rollbackError) {
        logErroTratado(
          'TelaFlashcardsMobile._salvarImportacao.rollback',
          rollbackError,
        );
      }
      rethrow;
    }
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

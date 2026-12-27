import '../app_theme.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../db/app_storage.dart';
import '../widgets/conteudo_flashcard.dart';
import '../flashcards_srs.dart' as srs;
import '../log_utils.dart';
import '../srs/revlog.dart';
import '../srs/srs_config.dart';
import '../desktop/componentes_desktop.dart';
import '../desktop/layout_desktop.dart';

class TelaEstudoFlashcards extends StatefulWidget {
  final String concursoId;
  final List<Map<String, dynamic>> cards;
  final String titulo;

  const TelaEstudoFlashcards({
    super.key,
    required this.concursoId,
    required this.cards,
    required this.titulo,
  });

  @override
  State<TelaEstudoFlashcards> createState() => _TelaEstudoFlashcardsState();
}

class _TelaEstudoFlashcardsState extends State<TelaEstudoFlashcards> {
  late List<Map<String, dynamic>> _cards;
  int _index = 0;
  bool _revelado = false;
  String? _opcaoSelecionada;
  final Map<String, int> _resultados = {
    'again': 0,
    'hard': 0,
    'good': 0,
    'easy': 0,
  };
  bool _houveMudanca = false;

  /// Ultima resposta, para poder desfazer (um nivel).
  _UltimaResposta? _ultima;
  DateTime _inicioCard = DateTime.now();

  /// Algoritmo por baralho (`srsAlgoritmo`); ausente = configuração global.
  Map<String, AlgoritmoSrs> _algoritmoPorDeck = {};

  @override
  void initState() {
    super.initState();
    _cards = List<Map<String, dynamic>>.from(widget.cards);
    _carregarAlgoritmosDosBaralhos();
  }

  Future<void> _carregarAlgoritmosDosBaralhos() async {
    try {
      final prefs = await AppStorage.getInstance();
      final decks = jsonDecode(prefs.getString('ct_flashcard_decks') ?? '[]');
      if (decks is! List) return;
      final cfg = SrsConfig.atual.value;
      final mapa = <String, AlgoritmoSrs>{
        for (final d in decks.whereType<Map>())
          if (d['id'] != null) d['id'].toString(): cfg.algoritmoParaDeck(d),
      };
      if (mounted) setState(() => _algoritmoPorDeck = mapa);
    } catch (e) {
      logErroTratado('TelaEstudoFlashcards._carregarAlgoritmos', e);
    }
  }

  AlgoritmoSrs _algoritmoDo(Map card) =>
      _algoritmoPorDeck[card['deckId']?.toString()] ??
      SrsConfig.atual.value.algoritmo;

  Color get _texto => Theme.of(context).colorScheme.onSurface;
  Color get _textoSuave => Theme.of(context).colorScheme.onSurfaceVariant;
  Color get _textoFraco =>
      Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.7);
  Color get _linha => Theme.of(context).dividerColor;
  Color get _painel => Theme.of(context).cardColor;

  Map<String, dynamic> get _cardAtual => _cards[_index];
  bool get _terminou => _index >= _cards.length;

  void _revelar() {
    if (_revelado) return;
    setState(() => _revelado = true);
  }

  void _selecionarOpcaoQuiz(String opcao) {
    if (_revelado) return;
    setState(() {
      _opcaoSelecionada = opcao;
      _revelado = true;
    });
  }

  Future<void> _responder(String qualidade) async {
    final card = _cardAtual;
    final agora = DateTime.now();
    final cardAntes = Map<String, dynamic>.from(card);
    final novoSrs = srs.reviewSrs(
      card,
      qualidade,
      algoritmo: _algoritmoDo(card),
      agora: agora,
    );
    card['srs'] = novoSrs;
    card['updatedAt'] = agora.toIso8601String();
    _houveMudanca = true;

    final tipo = (card['type'] ?? 'flip').toString();
    final correto = tipo == 'quiz' && _opcaoSelecionada != null
        ? _normalizarResposta(_opcaoSelecionada) ==
              _normalizarResposta(card['answer']?.toString())
        : qualidade != 'again';

    final entradaLog = montarEntradaLog(
      concursoId: widget.concursoId,
      cardAntes: cardAntes,
      srsDepois: novoSrs,
      quality: qualidade,
      correto: correto,
      agora: agora,
      duracaoMs: agora.difference(_inicioCard).inMilliseconds,
    );

    await _persistirCardELog(card, entradaLog);
    _ultima = _UltimaResposta(
      card: card,
      antes: cardAntes,
      entradaLog: entradaLog,
      qualidade: qualidade,
    );

    setState(() {
      _resultados[qualidade] = (_resultados[qualidade] ?? 0) + 1;
      _index += 1;
      _revelado = false;
      _opcaoSelecionada = null;
    });
    _inicioCard = DateTime.now();
  }

  /// Desfaz a ultima resposta: devolve o card ao estado anterior, tira a
  /// entrada do log e volta para o mesmo card.
  Future<void> _desfazer() async {
    final ultima = _ultima;
    if (ultima == null) return;
    _ultima = null;
    ultima.card
      ..clear()
      ..addAll(ultima.antes);
    await _reverterPersistencia(ultima.card, ultima.entradaLog);
    if (!mounted) return;
    setState(() {
      _resultados[ultima.qualidade] = (_resultados[ultima.qualidade] ?? 1) - 1;
      if (_index > 0) _index -= 1;
      _revelado = false;
      _opcaoSelecionada = null;
    });
    _inicioCard = DateTime.now();
  }

  Future<void> _reverterPersistencia(
    Map<String, dynamic> card,
    Map<String, dynamic> entradaLog,
  ) async {
    final prefs = await AppStorage.getInstance();
    try {
      final cards = jsonDecode(prefs.getString('ct_flashcards') ?? '[]');
      if (cards is List) {
        final i = cards.indexWhere((c) => c is Map && c['id'] == card['id']);
        if (i >= 0) cards[i] = card;
        await prefs.setString('ct_flashcards', jsonEncode(cards));
      }
      final log = jsonDecode(prefs.getString('ct_flashcard_log') ?? '[]');
      if (log is List) {
        final alvo = jsonEncode(entradaLog);
        final i = log.lastIndexWhere((e) => jsonEncode(e) == alvo);
        if (i >= 0) log.removeAt(i);
        await prefs.setString('ct_flashcard_log', jsonEncode(log));
      }
    } catch (e) {
      logErroTratado('TelaEstudoFlashcards._reverterPersistencia', e);
    }
  }

  String _normalizarResposta(String? valor) =>
      (valor ?? '').trim().toUpperCase();

  Future<void> _persistirCardELog(
    Map<String, dynamic> cardAtualizado,
    Map<String, dynamic> entradaLog,
  ) async {
    final prefs = await AppStorage.getInstance();

    // Atualiza o card dentro de ct_flashcards (lista completa, não só as
    // desta sessão) por id.
    final jsonCards = prefs.getString('ct_flashcards');
    List<dynamic> todosCards = [];
    if (jsonCards != null && jsonCards.isNotEmpty) {
      try {
        final decoded = jsonDecode(jsonCards);
        if (decoded is List) todosCards = decoded;
      } catch (e) {
        // Lista de flashcards salva corrompida: recomeça de uma lista
        // vazia — pior caso é perder cards antigos em vez de travar a
        // gravação da resposta atual, que é o que importa nesse momento.
        logErroTratado('TelaEstudoFlashcards._persistirCardELog[cards]', e);
      }
    }
    final idx = todosCards.indexWhere(
      (c) => c is Map && c['id'] == cardAtualizado['id'],
    );
    if (idx >= 0) {
      todosCards[idx] = cardAtualizado;
    } else {
      todosCards.add(cardAtualizado);
    }
    await prefs.setString('ct_flashcards', jsonEncode(todosCards));

    // Acrescenta a entrada no log.
    final jsonLog = prefs.getString('ct_flashcard_log');
    List<dynamic> todoLog = [];
    if (jsonLog != null && jsonLog.isNotEmpty) {
      try {
        final decoded = jsonDecode(jsonLog);
        if (decoded is List) todoLog = decoded;
      } catch (e) {
        // Log de flashcards salvo corrompido: recomeça de uma lista vazia
        // pelo mesmo motivo do bloco de cards acima.
        logErroTratado('TelaEstudoFlashcards._persistirCardELog[log]', e);
      }
    }
    todoLog.add(entradaLog);
    await prefs.setString('ct_flashcard_log', jsonEncode(todoLog));
  }

  /// Espaço vira o card; 1 a 4 avalia.
  Widget _comTeclado(Widget child) {
    final avaliacoes = {
      LogicalKeyboardKey.digit1: 'again',
      LogicalKeyboardKey.digit2: 'hard',
      LogicalKeyboardKey.digit3: 'good',
      LogicalKeyboardKey.digit4: 'easy',
    };
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): () {
          if (!_terminou &&
              !_revelado &&
              (_cardAtual['type'] ?? 'flip') == 'flip') {
            _revelar();
          }
        },
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true): () {
          _desfazer();
        },
        for (final tecla in avaliacoes.entries)
          SingleActivator(tecla.key): () {
            if (!_terminou && _revelado) _responder(tecla.value);
          },
      },
      child: Focus(autofocus: true, child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        // Nada a confirmar: cada resposta já é persistida na hora, então
        // sair no meio da sessão não perde progresso.
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.titulo, style: const TextStyle(fontSize: 15)),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context, _houveMudanca),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.undo),
              tooltip: 'Desfazer última resposta',
              onPressed: _ultima == null ? null : _desfazer,
            ),
          ],
        ),
        body: SafeArea(
          child: usarLayoutDesktop()
              ? _comTeclado(
                  LarguraMaxima(
                    largura: 760,
                    child: _terminou
                        ? _construirResultados()
                        : _construirCard(),
                  ),
                )
              : _terminou
              ? _construirResultados()
              : _construirCard(),
        ),
      ),
    );
  }

  Widget _construirResultados() {
    final total = _cards.length;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.check_circle, color: context.cores.sucesso, size: 64),
          const SizedBox(height: 16),
          Text(
            'Sessão concluída!',
            style: TextStyle(
              color: _texto,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '$total card(s) revisado(s)',
            style: TextStyle(color: _textoSuave),
          ),
          const SizedBox(height: 24),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.center,
            children: [
              _chipResultado(
                'Novamente',
                _resultados['again'] ?? 0,
                context.cores.erro,
              ),
              _chipResultado(
                'Difícil',
                _resultados['hard'] ?? 0,
                context.cores.alerta,
              ),
              _chipResultado(
                'Bom',
                _resultados['good'] ?? 0,
                context.cores.marca,
              ),
              _chipResultado(
                'Fácil',
                _resultados['easy'] ?? 0,
                context.cores.sucesso,
              ),
            ],
          ),
          const SizedBox(height: 32),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: context.cores.sucesso,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                'Concluir',
                style: TextStyle(color: _texto, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chipResultado(String rotulo, int valor, Color cor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cor.withValues(alpha: 0.4)),
      ),
      child: Text(
        '$rotulo: $valor',
        style: TextStyle(color: cor, fontWeight: FontWeight.bold, fontSize: 12),
      ),
    );
  }

  Widget _construirCard() {
    final card = _cardAtual;
    final tipo = (card['type'] ?? 'flip').toString();
    final progresso = _index / _cards.length;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Card ${_index + 1}/${_cards.length}',
                style: TextStyle(color: _textoSuave, fontSize: 12),
              ),
              Text(
                tipo == 'quiz'
                    ? 'Questão'
                    : tipo == 'cespe'
                    ? 'Certo/Errado'
                    : 'Flip',
                style: TextStyle(
                  color: _textoFraco,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progresso,
              minHeight: 5,
              backgroundColor: _linha,
              color: context.cores.marca,
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                GestureDetector(
                  onTap: tipo == 'flip' ? _revelar : null,
                  child: Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(minHeight: 220),
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: _painel,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _linha),
                    ),
                    child: Center(
                      child: ConteudoFlashcard(
                        card['front']?.toString(),
                        estilo: TextStyle(color: _texto, fontSize: 18),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (tipo == 'quiz') ..._construirOpcoesQuiz(card),
                if (tipo == 'cespe') ..._construirCespe(card),
                if (tipo == 'flip') ..._construirVersoFlip(card),
              ],
            ),
          ),
        ),
        if (_revelado)
          _construirBotoesQualidade()
        else if (tipo != 'flip')
          _dicaToqueParaResponder(),
      ],
    );
  }

  Widget _dicaToqueParaResponder() {
    return Padding(
      padding: EdgeInsets.only(bottom: 24),
      child: Text(
        'Escolha uma opção acima para revelar o gabarito',
        style: TextStyle(color: _textoFraco, fontSize: 12),
      ),
    );
  }

  List<Widget> _construirVersoFlip(Map<String, dynamic> card) {
    if (!_revelado) {
      return [
        const SizedBox(height: 8),
        Text(
          usarLayoutDesktop()
              ? 'Clique no card ou tecle espaço; depois 1 a 4 para avaliar'
              : 'Toque no card para virar',
          style: TextStyle(color: _textoFraco, fontSize: 12),
        ),
      ];
    }
    return [
      const SizedBox(height: 16),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: _painel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.cores.marca.withValues(alpha: 0.4)),
        ),
        child: ConteudoFlashcard(
          card['back']?.toString(),
          estilo: TextStyle(color: _textoSuave, fontSize: 15),
        ),
      ),
    ];
  }

  List<Widget> _construirOpcoesQuiz(Map<String, dynamic> card) {
    final opcoes = (card['options'] is List)
        ? List<dynamic>.from(card['options'])
        : [];
    final resposta = _normalizarResposta(card['answer']?.toString());
    final letras = ['A', 'B', 'C', 'D', 'E', 'F'];

    return [
      for (int i = 0; i < opcoes.length; i++)
        if (srs.htmlTemConteudo(opcoes[i]?.toString()))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _opcaoQuiz(
              letras[i],
              srs.htmlParaTexto(opcoes[i].toString()),
              letras[i] == resposta,
            ),
          ),
    ];
  }

  Widget _opcaoQuiz(String letra, String texto, bool ehCorreta) {
    Color corBorda = _linha;
    Color corFundo = Colors.transparent;
    IconData? icone;

    if (_revelado) {
      if (ehCorreta) {
        corBorda = context.cores.sucesso;
        corFundo = context.cores.sucesso.withValues(alpha: 0.12);
        icone = Icons.check_circle;
      } else if (letra == _opcaoSelecionada) {
        corBorda = context.cores.erro;
        corFundo = context.cores.erro.withValues(alpha: 0.1);
        icone = Icons.cancel;
      }
    } else if (letra == _opcaoSelecionada) {
      corBorda = context.cores.marca;
    }

    return InkWell(
      onTap: () => _selecionarOpcaoQuiz(letra),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: corFundo,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: corBorda),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 12,
              backgroundColor: _linha,
              child: Text(letra, style: TextStyle(fontSize: 11, color: _texto)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(texto, style: TextStyle(color: _texto)),
            ),
            if (icone != null) Icon(icone, color: corBorda, size: 20),
          ],
        ),
      ),
    );
  }

  List<Widget> _construirCespe(Map<String, dynamic> card) {
    final resposta = _normalizarResposta(card['answer']?.toString());
    if (!_revelado) {
      return [
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => _selecionarOpcaoQuiz('CERTO'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  side: BorderSide(color: _linha),
                ),
                child: Text('CERTO', style: TextStyle(color: _texto)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton(
                onPressed: () => _selecionarOpcaoQuiz('ERRADO'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  side: BorderSide(color: _linha),
                ),
                child: Text('ERRADO', style: TextStyle(color: _texto)),
              ),
            ),
          ],
        ),
      ];
    }
    final explicacao = srs.htmlParaTexto(card['explanation']?.toString());
    return [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _painel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color:
                (resposta == _opcaoSelecionada
                        ? context.cores.sucesso
                        : context.cores.erro)
                    .withValues(alpha: 0.5),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Gabarito: $resposta',
              style: TextStyle(color: _texto, fontWeight: FontWeight.bold),
            ),
            if (explicacao.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                explicacao,
                style: TextStyle(color: _textoSuave, fontSize: 13),
              ),
            ],
          ],
        ),
      ),
    ];
  }

  Widget _construirBotoesQualidade() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(color: _painel),
      child: Row(
        children: [
          _botaoQualidade('Novamente', 'again', context.cores.erro),
          const SizedBox(width: 8),
          _botaoQualidade('Difícil', 'hard', context.cores.alerta),
          const SizedBox(width: 8),
          _botaoQualidade('Bom', 'good', context.cores.marca),
          const SizedBox(width: 8),
          _botaoQualidade('Fácil', 'easy', context.cores.sucesso),
        ],
      ),
    );
  }

  Widget _botaoQualidade(String rotulo, String valor, Color cor) {
    final previsao = srs.previsaoIntervalo(
      _cardAtual,
      valor,
      algoritmo: _algoritmoDo(_cardAtual),
    );
    return Expanded(
      child: Column(
        children: [
          ElevatedButton(
            onPressed: () => _responder(valor),
            style: ElevatedButton.styleFrom(
              backgroundColor: cor.withValues(alpha: 0.15),
              foregroundColor: cor,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: cor.withValues(alpha: 0.5)),
              ),
            ),
            child: Text(
              rotulo,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            previsao,
            style: TextStyle(fontSize: 9, color: cor.withValues(alpha: 0.7)),
          ),
        ],
      ),
    );
  }
}

/// Estado guardado para desfazer a ultima resposta.
class _UltimaResposta {
  _UltimaResposta({
    required this.card,
    required this.antes,
    required this.entradaLog,
    required this.qualidade,
  });

  final Map<String, dynamic> card;
  final Map<String, dynamic> antes;
  final Map<String, dynamic> entradaLog;
  final String qualidade;
}

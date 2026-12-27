import '../app_theme.dart';
import 'package:flutter/material.dart';

import '../ankidroid/ankidroid_gateway.dart';
import '../ankidroid/ankidroid_sync_service.dart';
import '../flashcards_srs.dart' as srs;
import '../log_utils.dart';

/// Revisa pelo app os cards de um baralho que está no AnkiDroid.
/// Quem escolhe o card e calcula o próximo intervalo é o AnkiDroid; o app só
/// mostra e devolve a resposta (DOCS/ANKIDROID.md).
class TelaRevisaoAnkiDroid extends StatefulWidget {
  const TelaRevisaoAnkiDroid({
    super.key,
    required this.ankiDeckId,
    required this.nomeBaralho,
    this.gateway,
  });

  final int ankiDeckId;
  final String nomeBaralho;
  final AnkiDroidGateway? gateway;

  @override
  State<TelaRevisaoAnkiDroid> createState() => _TelaRevisaoAnkiDroidState();
}

class _TelaRevisaoAnkiDroidState extends State<TelaRevisaoAnkiDroid> {
  late final AnkiDroidGateway _g = widget.gateway ?? criarAnkiDroidGateway();
  AnkiDroidCardRevisao? _card;
  bool _carregando = true;
  bool _revelado = false;
  String? _erro;
  int _respondidos = 0;
  DateTime _inicio = DateTime.now();

  static const _rotulos = ['Errei', 'Difícil', 'Bom', 'Fácil'];
  static const _cores = [
    Color(0xFFc0392b),
    Color(0xFFe67e22),
    AppBrand.emerald,
    Color(0xFF2980b9),
  ];

  @override
  void initState() {
    super.initState();
    _proximo();
  }

  Future<void> _proximo() async {
    setState(() {
      _carregando = true;
      _revelado = false;
      _erro = null;
    });
    try {
      final c = await _g.proximoCard(widget.ankiDeckId);
      if (!mounted) return;
      setState(() {
        _card = c;
        _carregando = false;
        _inicio = DateTime.now();
      });
    } catch (e) {
      logErroTratado('TelaRevisaoAnkiDroid._proximo', e);
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _erro = e is AnkiDroidException && e.semPermissao
            ? 'O Cronos Edital perdeu a permissão de acessar o AnkiDroid.'
            : 'Não foi possível falar com o AnkiDroid agora.';
      });
    }
  }

  Future<void> _responder(int ease) async {
    final c = _card;
    if (c == null) return;
    setState(() => _carregando = true);
    try {
      await _g.responder(
        c.noteId,
        c.ord,
        ease,
        DateTime.now().difference(_inicio),
      );
      _respondidos++;
      AnkiDroidSyncService.alteracoes.value++;
    } catch (e) {
      logErroTratado('TelaRevisaoAnkiDroid._responder', e);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('O AnkiDroid não aceitou a resposta.')),
        );
      }
    }
    await _proximo();
  }

  Future<void> _acaoCard(String acao) async {
    final c = _card;
    if (c == null) return;
    try {
      if (acao == 'enterrar') await _g.enterrar(c.noteId, c.ord);
      if (acao == 'suspender') await _g.suspender(c.noteId, c.ord);
      AnkiDroidSyncService.alteracoes.value++;
    } catch (e) {
      logErroTratado('TelaRevisaoAnkiDroid._acaoCard', e);
    }
    await _proximo();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.nomeBaralho, style: const TextStyle(fontSize: 16)),
        actions: [
          IconButton(
            icon: const Icon(Icons.open_in_new),
            tooltip: 'Abrir o AnkiDroid',
            onPressed: () => _g.abrirAnkiDroid(),
          ),
          if (_card != null)
            PopupMenuButton<String>(
              onSelected: _acaoCard,
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'enterrar',
                  child: Text('Enterrar até amanhã'),
                ),
                PopupMenuItem(
                  value: 'suspender',
                  child: Text('Suspender card'),
                ),
              ],
            ),
        ],
      ),
      body: SafeArea(child: _corpo()),
    );
  }

  Widget _corpo() {
    if (_carregando) return const Center(child: CircularProgressIndicator());
    if (_erro != null) {
      return _mensagem(
        Icons.error_outline,
        _erro!,
        acao: ('Tentar de novo', _proximo),
      );
    }
    final c = _card;
    if (c == null) {
      return _mensagem(
        Icons.check_circle_outline,
        _respondidos == 0
            ? 'Nada para revisar neste baralho hoje no AnkiDroid.'
            : 'Fim por hoje: $_respondidos card(s) revisados.\nO AnkiDroid já agendou as próximas revisões.',
        acao: ('Voltar', () async => Navigator.pop(context, _respondidos > 0)),
      );
    }
    final pergunta = textoDoCardAnki(c.pergunta);
    final resposta = textoDoCardAnki(c.resposta);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(
            children: [
              const Icon(Icons.sync_alt, size: 14, color: Colors.grey),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Agendado pelo AnkiDroid • $_respondidos revisado(s)',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SelectableText(
                  pergunta,
                  style: const TextStyle(fontSize: 18, height: 1.4),
                ),
                if (_revelado) ...[
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Divider(),
                  ),
                  SelectableText(
                    resposta,
                    style: const TextStyle(fontSize: 17, height: 1.4),
                  ),
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: _revelado ? _botoes(c) : _botaoMostrar(),
        ),
      ],
    );
  }

  Widget _botaoMostrar() => SizedBox(
    width: double.infinity,
    height: 52,
    child: FilledButton(
      onPressed: () => setState(() => _revelado = true),
      child: const Text('Mostrar resposta'),
    ),
  );

  Widget _botoes(AnkiDroidCardRevisao c) {
    final n = c.botoes.clamp(2, 4);
    // Com 2 ou 3 botões (cards em aprendizado em versões antigas) o AnkiDroid
    // usa as primeiras eases; mantemos a mesma ordem.
    return Row(
      children: [
        for (var i = 0; i < n; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: SizedBox(
                height: 60,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _cores[i],
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                  ),
                  onPressed: () => _responder(i + 1),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(_rotulos[i], style: const TextStyle(fontSize: 13)),
                      if (i < c.intervalos.length)
                        Text(
                          c.intervalos[i],
                          style: const TextStyle(fontSize: 11),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _mensagem(
    IconData icone,
    String texto, {
    (String, Future<void> Function())? acao,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icone, size: 48, color: Colors.grey),
            const SizedBox(height: 12),
            Text(texto, textAlign: TextAlign.center),
            if (acao != null) ...[
              const SizedBox(height: 16),
              OutlinedButton(onPressed: acao.$2, child: Text(acao.$1)),
            ],
          ],
        ),
      ),
    );
  }
}

/// O AnkiDroid devolve o card renderizado em HTML (com `<style>`); a tela
/// mostra só o texto, com blocos virando quebras de linha.
String textoDoCardAnki(String html) {
  final limpo = html
      .replaceAll(
        RegExp(r'<style[^>]*>[\s\S]*?</style>', caseSensitive: false),
        '',
      )
      .replaceAll(
        RegExp(r'<script[^>]*>[\s\S]*?</script>', caseSensitive: false),
        '',
      )
      .replaceAll(RegExp(r'\[sound:[^\]]*\]'), '')
      .replaceAllMapped(
        RegExp(r'<(div|hr|p)\b', caseSensitive: false),
        (m) => m[1]!.toLowerCase() == 'hr' ? '\n\n<hr' : '\n<${m[1]}',
      );
  return srs
      .htmlParaTexto(limpo)
      .replaceAll(RegExp(r'[ \t]+\n'), '\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

/// O AnkiDroid isola os números com marcas Unicode (U+2066–U+2069).
String limparIntervaloAnki(String s) =>
    s.replaceAll(RegExp('[\u2066-\u2069\u200e\u200f]'), '');

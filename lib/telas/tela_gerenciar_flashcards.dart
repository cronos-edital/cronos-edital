import '../app_theme.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../db/app_storage.dart';
import '../flashcards_srs.dart' as srs;
import '../log_utils.dart';
import '../desktop/componentes_desktop.dart';
import '../desktop/layout_desktop.dart';

class TelaGerenciarFlashcards extends StatefulWidget {
  final String deckId;
  final String nomeBaralho;

  const TelaGerenciarFlashcards({
    super.key,
    required this.deckId,
    required this.nomeBaralho,
  });

  @override
  State<TelaGerenciarFlashcards> createState() =>
      _TelaGerenciarFlashcardsState();
}

class _TelaGerenciarFlashcardsState extends State<TelaGerenciarFlashcards> {
  bool _carregando = true;
  List<Map<String, dynamic>> _cards = [];
  bool _houveMudanca = false;
  final TextEditingController _busca = TextEditingController();
  String _filtro = 'todos';

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  static String _semHtml(Object? v) =>
      (v ?? '').toString().replaceAll(RegExp(r'<[^>]*>'), ' ').toLowerCase();

  /// Cards que passam na busca (frente/verso) e no filtro de estado.
  List<Map<String, dynamic>> get _visiveis {
    final q = _busca.text.trim().toLowerCase();
    return _cards.where((c) {
      if (q.isNotEmpty &&
          !_semHtml(c['front']).contains(q) &&
          !_semHtml(c['back']).contains(q)) {
        return false;
      }
      return switch (_filtro) {
        'pendentes' => srs.isDue(c),
        'suspensos' => c['suspended'] == true,
        _ => true,
      };
    }).toList();
  }

  Widget _barraBusca() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
    child: Column(
      children: [
        TextField(
          controller: _busca,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Buscar na frente ou no verso...',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _busca.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear),
                    tooltip: 'Limpar busca',
                    onPressed: () => setState(_busca.clear),
                  ),
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final (id, rotulo) in [
              ('todos', 'Todos'),
              ('pendentes', 'Pendentes'),
              ('suspensos', 'Suspensos'),
            ])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(rotulo),
                  selected: _filtro == id,
                  onSelected: (_) => setState(() => _filtro = id),
                ),
              ),
          ],
        ),
      ],
    ),
  );

  Future<void> _carregar() async {
    setState(() => _carregando = true);
    final prefs = await AppStorage.getInstance();
    final todos = _decodificarLista(prefs.getString('ct_flashcards'));
    setState(() {
      _cards = todos
          .where((c) => (c['deckId'] ?? '').toString() == widget.deckId)
          .toList();
      _carregando = false;
    });
  }

  List<Map<String, dynamic>> _decodificarLista(String? json) {
    if (json == null || json.isEmpty) return [];
    try {
      final d = jsonDecode(json);
      if (d is List) {
        return d.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (e) {
      // Coleção salva em formato antigo/corrompido: trata como vazia — a
      // tela de gerenciamento simplesmente fica sem cards pra esse baralho.
      logErroTratado('TelaGerenciarFlashcards._decodificarLista', e);
    }
    return [];
  }

  Future<void> _salvarTodos() async {
    final prefs = await AppStorage.getInstance();
    final todos = _decodificarLista(prefs.getString('ct_flashcards'));
    for (final atualizado in _cards) {
      final idx = todos.indexWhere((c) => c['id'] == atualizado['id']);
      if (idx >= 0) {
        todos[idx] = atualizado;
      }
    }
    await prefs.setString('ct_flashcards', jsonEncode(todos));
    _houveMudanca = true;
  }

  Future<void> _resetarProgresso(Map<String, dynamic> card) async {
    setState(() => card['srs'] = srs.initSrs());
    await _salvarTodos();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Progresso resetado — o card volta a ser "novo".'),
        ),
      );
    }
  }

  Future<void> _alternarSuspenso(Map<String, dynamic> card) async {
    setState(() => card['suspended'] = !(card['suspended'] == true));
    await _salvarTodos();
  }

  Future<void> _excluirCard(Map<String, dynamic> card) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir card?'),
        content: const Text('Essa ação não pode ser desfeita.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: context.cores.erro),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;

    final prefs = await AppStorage.getInstance();
    final todos = _decodificarLista(prefs.getString('ct_flashcards'));
    todos.removeWhere((c) => c['id'] == card['id']);
    await prefs.setString('ct_flashcards', jsonEncode(todos));
    _houveMudanca = true;
    setState(() => _cards.removeWhere((c) => c['id'] == card['id']));
  }

  Color _corStatus(String status) {
    switch (status) {
      case 'Suspenso':
        return Colors.grey;
      case 'Aprendendo':
        return context.cores.alerta;
      case 'Em revisão':
        return context.cores.sucesso;
      default:
        return context.cores.marca;
    }
  }

  Widget _cartaoDoCard(Map<String, dynamic> card) {
    final srsInfo = (card['srs'] is Map)
        ? Map<String, dynamic>.from(card['srs'])
        : srs.initSrs();
    final status = srs.statusLegivel(card);
    final frente = srs.htmlParaTexto(card['front']?.toString());
    final ease = srsInfo['ease'] is num
        ? (srsInfo['ease'] as num).toStringAsFixed(2)
        : '—';
    final intervalo = srsInfo['interval'] is num
        ? srs.formatarIntervalo(srsInfo['interval'] as num)
        : '—';
    final revisoes = srsInfo['reviews']?.toString() ?? '0';
    final lapsos = srsInfo['lapses']?.toString() ?? '0';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    frente.isEmpty ? '(sem conteúdo)' : frente,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _corStatus(status).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    status,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: _corStatus(status),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                _infoMini('Facilidade', ease),
                _infoMini('Próx. intervalo', intervalo),
                _infoMini('Revisões', revisoes),
                _infoMini('Erros', lapsos),
              ],
            ),
            const Divider(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: () => _resetarProgresso(card),
                  icon: const Icon(Icons.replay, size: 16),
                  label: const Text('Resetar', style: TextStyle(fontSize: 12)),
                ),
                TextButton.icon(
                  onPressed: () => _alternarSuspenso(card),
                  icon: Icon(
                    card['suspended'] == true
                        ? Icons.play_circle_outline
                        : Icons.pause_circle_outline,
                    size: 16,
                  ),
                  label: Text(
                    card['suspended'] == true ? 'Reativar' : 'Suspender',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                IconButton(
                  onPressed: () => _excluirCard(card),
                  icon: Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: context.cores.erro,
                  ),
                  tooltip: 'Excluir card',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {},
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            'Gerenciar — ${widget.nomeBaralho}',
            style: const TextStyle(fontSize: 15),
          ),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.pop(context, _houveMudanca),
          ),
        ),
        body: _carregando
            ? const Center(child: CircularProgressIndicator())
            : _cards.isEmpty
            ? const Center(
                child: Text(
                  'Nenhum card neste baralho.',
                  style: TextStyle(color: Colors.grey),
                ),
              )
            : Column(
                children: [
                  _barraBusca(),
                  Expanded(child: _lista(_visiveis)),
                ],
              ),
      ),
    );
  }

  Widget _lista(List<Map<String, dynamic>> cards) {
    if (cards.isEmpty) {
      return const Center(
        child: Text(
          'Nenhum card encontrado.',
          style: TextStyle(color: Colors.grey),
        ),
      );
    }
    return usarLayoutDesktop()
        ? SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: GradeCartoes(
              larguraMinima: 380,
              children: [for (final card in cards) _cartaoDoCard(card)],
            ),
          )
        : ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: cards.length,
            itemBuilder: (context, index) => _cartaoDoCard(cards[index]),
          );
  }

  Widget _infoMini(String rotulo, String valor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          rotulo.toUpperCase(),
          style: const TextStyle(
            fontSize: 8,
            color: Colors.grey,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          valor,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

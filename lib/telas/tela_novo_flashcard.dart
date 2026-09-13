import 'dart:convert';
import 'package:flutter/material.dart';
import '../db/app_storage.dart';
import '../flashcards_srs.dart' as srs;
import '../log_utils.dart';

class TelaNovoFlashcard extends StatefulWidget {
  final String concursoId;
  final List<Map<String, dynamic>>
  decks; // baralhos já existentes deste concurso
  final String? deckIdInicial;

  const TelaNovoFlashcard({
    super.key,
    required this.concursoId,
    required this.decks,
    this.deckIdInicial,
  });

  @override
  State<TelaNovoFlashcard> createState() => _TelaNovoFlashcardState();
}

class _TelaNovoFlashcardState extends State<TelaNovoFlashcard> {
  String _tipo = 'flip'; // flip | quiz | cespe
  String? _deckId;
  bool _criandoNovoBaralho = false;
  final _novoBaralhoController = TextEditingController();

  final _frenteController = TextEditingController();
  final _versoController = TextEditingController(); // flip
  final List<TextEditingController> _opcoesControllers = List.generate(
    4,
    (_) => TextEditingController(),
  );
  int _opcaoCorretaQuiz = 0; // índice da opção certa, para o tipo 'quiz'
  bool _respostaCertoCespe = true; // para o tipo 'cespe'
  final _explicacaoController = TextEditingController();

  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    if (widget.deckIdInicial != null &&
        widget.decks.any((d) => d['id'].toString() == widget.deckIdInicial)) {
      _deckId = widget.deckIdInicial;
    } else if (widget.decks.isNotEmpty) {
      _deckId = widget.decks.first['id'].toString();
    } else {
      _criandoNovoBaralho = true;
    }
  }

  @override
  void dispose() {
    _novoBaralhoController.dispose();
    _frenteController.dispose();
    _versoController.dispose();
    for (final c in _opcoesControllers) {
      c.dispose();
    }
    _explicacaoController.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    if (_frenteController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Preencha a frente/pergunta do card.')),
      );
      return;
    }
    if (_criandoNovoBaralho && _novoBaralhoController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Dê um nome ao novo baralho.')),
      );
      return;
    }
    if (_tipo == 'flip' && _versoController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Preencha o verso do card.')),
      );
      return;
    }
    if (_tipo == 'quiz') {
      final opcoesPreenchidas = _opcoesControllers
          .where((c) => c.text.trim().isNotEmpty)
          .length;
      if (opcoesPreenchidas < 2) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Preencha pelo menos 2 alternativas.')),
        );
        return;
      }
    }

    setState(() => _salvando = true);
    final prefs = await AppStorage.getInstance();
    final agora = DateTime.now();

    // Baralho: usa o selecionado, ou cria um novo.
    String deckId;
    if (_criandoNovoBaralho) {
      deckId = 'deck_${agora.microsecondsSinceEpoch}';
      final decksAtuais = _decodificarLista(
        prefs.getString('ct_flashcard_decks'),
      );
      decksAtuais.add({
        'id': deckId,
        'concursoId': widget.concursoId,
        'nome': _novoBaralhoController.text.trim(),
        'parentId': null,
        'order': decksAtuais.length,
      });
      await prefs.setString('ct_flashcard_decks', jsonEncode(decksAtuais));
    } else {
      deckId = _deckId!;
    }

    final novoCard = <String, dynamic>{
      'id': 'card_${agora.microsecondsSinceEpoch}',
      'concursoId': widget.concursoId,
      'deckId': deckId,
      'type': _tipo,
      'front': _frenteController.text.trim(),
      'createdAt': agora.toIso8601String(),
      'srs': srs.initSrs(),
    };

    if (_tipo == 'flip') {
      novoCard['back'] = _versoController.text.trim();
    } else if (_tipo == 'quiz') {
      final opcoes = _opcoesControllers.map((c) => c.text.trim()).toList();
      novoCard['options'] = opcoes;
      // 'answer' guarda a LETRA da opção correta (A, B, C, D), igual ao desktop.
      final letras = ['A', 'B', 'C', 'D'];
      novoCard['answer'] = letras[_opcaoCorretaQuiz];
      if (_explicacaoController.text.trim().isNotEmpty) {
        novoCard['explanation'] = _explicacaoController.text.trim();
      }
    } else if (_tipo == 'cespe') {
      novoCard['answer'] = _respostaCertoCespe ? 'CERTO' : 'ERRADO';
      if (_explicacaoController.text.trim().isNotEmpty) {
        novoCard['explanation'] = _explicacaoController.text.trim();
      }
    }

    final cardsAtuais = _decodificarLista(prefs.getString('ct_flashcards'));
    cardsAtuais.add(novoCard);
    await prefs.setString('ct_flashcards', jsonEncode(cardsAtuais));

    setState(() => _salvando = false);
    if (mounted) Navigator.pop(context, true);
  }

  List<Map<String, dynamic>> _decodificarLista(String? json) {
    if (json == null || json.isEmpty) return [];
    try {
      final d = jsonDecode(json);
      if (d is List) {
        return d.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (e) {
      // Coleção salva em formato antigo/corrompido: trata como vazia — o
      // novo card/baralho é criado do zero em vez de travar o salvamento.
      logErroTratado('TelaNovoFlashcard._decodificarLista', e);
    }
    return [];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Novo Flashcard')),
      body: ListView(
        padding: const EdgeInsets.all(16).copyWith(bottom: 40),
        children: [
          const Text(
            'TIPO DE CARD',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'flip',
                label: Text('Básico'),
                icon: Icon(Icons.flip_outlined),
              ),
              ButtonSegment(
                value: 'quiz',
                label: Text('Múltipla escolha'),
                icon: Icon(Icons.checklist),
              ),
              ButtonSegment(
                value: 'cespe',
                label: Text('Certo/Errado'),
                icon: Icon(Icons.rule),
              ),
            ],
            selected: {_tipo},
            onSelectionChanged: (novo) => setState(() => _tipo = novo.first),
            showSelectedIcon: false,
          ),
          const SizedBox(height: 20),

          const Text(
            'BARALHO',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          if (!_criandoNovoBaralho && widget.decks.isNotEmpty)
            DropdownButtonFormField<String>(
              initialValue: _deckId,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
              items: widget.decks
                  .map(
                    (d) => DropdownMenuItem(
                      value: d['id'].toString(),
                      child: Text(
                        d['nome'] ?? d['name'] ?? 'Baralho',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _deckId = v),
            ),
          TextButton.icon(
            onPressed: () =>
                setState(() => _criandoNovoBaralho = !_criandoNovoBaralho),
            icon: Icon(_criandoNovoBaralho ? Icons.close : Icons.add),
            label: Text(
              _criandoNovoBaralho
                  ? 'Usar baralho existente'
                  : 'Criar novo baralho',
            ),
          ),
          if (_criandoNovoBaralho)
            TextFormField(
              controller: _novoBaralhoController,
              decoration: const InputDecoration(
                labelText: 'Nome do novo baralho',
                border: OutlineInputBorder(),
              ),
            ),

          const SizedBox(height: 20),
          const Text(
            'CONTEÚDO',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _frenteController,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: _tipo == 'flip' ? 'Frente' : 'Pergunta',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),

          if (_tipo == 'flip')
            TextFormField(
              controller: _versoController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Verso (resposta)',
                border: OutlineInputBorder(),
              ),
            ),

          if (_tipo == 'quiz') ...[
            RadioGroup<int>(
              groupValue: _opcaoCorretaQuiz,
              onChanged: (v) => setState(() => _opcaoCorretaQuiz = v!),
              child: Column(
                children: [
                  for (int i = 0; i < _opcoesControllers.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Radio<int>(value: i),
                          Expanded(
                            child: TextFormField(
                              controller: _opcoesControllers[i],
                              decoration: InputDecoration(
                                labelText:
                                    'Alternativa ${String.fromCharCode(65 + i)}',
                                border: const OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const Text(
              'Marque a alternativa correta com o botão à esquerda.',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _explicacaoController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Explicação (opcional)',
                border: OutlineInputBorder(),
              ),
            ),
          ],

          if (_tipo == 'cespe') ...[
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('CERTO')),
                ButtonSegment(value: false, label: Text('ERRADO')),
              ],
              selected: {_respostaCertoCespe},
              onSelectionChanged: (v) =>
                  setState(() => _respostaCertoCespe = v.first),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _explicacaoController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Explicação/justificativa (opcional)',
                border: OutlineInputBorder(),
              ),
            ),
          ],

          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _salvando ? null : _salvar,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: _salvando
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Salvar card'),
            ),
          ),
        ],
      ),
    );
  }
}

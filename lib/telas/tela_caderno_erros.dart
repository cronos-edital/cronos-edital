import 'package:flutter/material.dart';

import '../servicos/caderno_erros_service.dart';

enum _FiltroSituacao { hoje, todos, arquivados }

/// Caderno de erros do concurso (issue #76).
class TelaCadernoErros extends StatefulWidget {
  const TelaCadernoErros({
    super.key,
    required this.concursoId,
    required this.nomeConcurso,
    this.servico,
  });

  final String concursoId;
  final String nomeConcurso;
  final CadernoErrosService? servico;

  @override
  State<TelaCadernoErros> createState() => _TelaCadernoErrosState();
}

class _TelaCadernoErrosState extends State<TelaCadernoErros> {
  late final CadernoErrosService _servico =
      widget.servico ?? CadernoErrosService();
  List<ItemCadernoErros> _itens = [];
  bool _carregando = true;
  _FiltroSituacao _situacao = _FiltroSituacao.hoje;
  String? _materia;
  String? _banca;
  MotivoErro? _motivo;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final itens = await _servico.listar(concursoId: widget.concursoId);
    if (!mounted) return;
    setState(() {
      _itens = itens;
      _carregando = false;
    });
  }

  List<ItemCadernoErros> get _filtrados {
    final hoje = DateTime.now();
    return _itens.where((i) {
      switch (_situacao) {
        case _FiltroSituacao.hoje:
          if (!i.vencido(hoje)) return false;
        case _FiltroSituacao.todos:
          if (i.arquivado) return false;
        case _FiltroSituacao.arquivados:
          if (!i.arquivado) return false;
      }
      if (_materia != null && i.materia != _materia) return false;
      if (_banca != null && i.banca != _banca) return false;
      if (_motivo != null && i.motivo != _motivo) return false;
      return true;
    }).toList()..sort((a, b) => b.erros.compareTo(a.erros));
  }

  Future<void> _revisar(ItemCadernoErros item) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _TelaRevisaoErro(item: item, servico: _servico),
      ),
    );
    await _carregar();
  }

  @override
  Widget build(BuildContext context) {
    final materias =
        _itens.map((i) => i.materia).where((m) => m.isNotEmpty).toSet().toList()
          ..sort();
    final bancas =
        _itens.map((i) => i.banca).where((b) => b.isNotEmpty).toSet().toList()
          ..sort();
    final lista = _filtrados;
    final hoje = DateTime.now();
    final pendentesHoje = _itens.where((i) => i.vencido(hoje)).length;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Caderno de erros — ${widget.nomeConcurso}',
          style: const TextStyle(fontSize: 16),
        ),
      ),
      floatingActionButton: pendentesHoje == 0
          ? null
          : FloatingActionButton.extended(
              heroTag: null,
              icon: const Icon(Icons.play_arrow),
              label: Text('Revisar $pendentesHoje'),
              onPressed: () =>
                  _revisar(_itens.firstWhere((i) => i.vencido(hoje))),
            ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: SegmentedButton<_FiltroSituacao>(
                    segments: [
                      ButtonSegment(
                        value: _FiltroSituacao.hoje,
                        label: Text('Para hoje ($pendentesHoje)'),
                      ),
                      const ButtonSegment(
                        value: _FiltroSituacao.todos,
                        label: Text('Ativos'),
                      ),
                      const ButtonSegment(
                        value: _FiltroSituacao.arquivados,
                        label: Text('Arquivados'),
                      ),
                    ],
                    selected: {_situacao},
                    onSelectionChanged: (s) =>
                        setState(() => _situacao = s.first),
                  ),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      _filtro<String>(
                        'Matéria',
                        _materia,
                        materias,
                        (v) => setState(() => _materia = v),
                        (m) => m,
                      ),
                      const SizedBox(width: 8),
                      _filtro<String>(
                        'Banca',
                        _banca,
                        bancas,
                        (v) => setState(() => _banca = v),
                        (b) => b,
                      ),
                      const SizedBox(width: 8),
                      _filtro<MotivoErro>(
                        'Motivo',
                        _motivo,
                        MotivoErro.values,
                        (v) => setState(() => _motivo = v),
                        (m) => m.rotulo,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: lista.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              _itens.isEmpty
                                  ? 'Nenhuma questão errada ainda. Questões erradas '
                                        'nos simulados entram aqui automaticamente.'
                                  : 'Nada neste filtro.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.only(bottom: 96),
                          itemCount: lista.length,
                          itemBuilder: (context, i) {
                            final item = lista[i];
                            return ListTile(
                              title: Text(
                                item.enunciado,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                [
                                  if (item.materia.isNotEmpty) item.materia,
                                  if (item.banca.isNotEmpty) item.banca,
                                  '${item.erros} erro(s)',
                                  if (item.motivo != null) item.motivo!.rotulo,
                                  if (item.proximaRevisao != null &&
                                      !item.arquivado)
                                    'revisar ${item.proximaRevisao!.day.toString().padLeft(2, '0')}/${item.proximaRevisao!.month.toString().padLeft(2, '0')}',
                                ].join(' · '),
                              ),
                              trailing: item.flashcardId != null
                                  ? const Tooltip(
                                      message: 'Já virou flashcard',
                                      child: Icon(Icons.style, size: 18),
                                    )
                                  : null,
                              onTap: () => _revisar(item),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }

  Widget _filtro<T>(
    String rotulo,
    T? atual,
    List<T> opcoes,
    ValueChanged<T?> aoMudar,
    String Function(T) texto,
  ) {
    return PopupMenuButton<T?>(
      tooltip: rotulo,
      onSelected: aoMudar,
      itemBuilder: (_) => [
        PopupMenuItem<T?>(
          value: null,
          child: Text('Todas (${rotulo.toLowerCase()})'),
        ),
        for (final o in opcoes)
          PopupMenuItem<T?>(value: o, child: Text(texto(o))),
      ],
      child: Chip(
        avatar: const Icon(Icons.filter_list, size: 16),
        label: Text(atual == null ? rotulo : texto(atual)),
      ),
    );
  }
}

class _TelaRevisaoErro extends StatefulWidget {
  const _TelaRevisaoErro({required this.item, required this.servico});

  final ItemCadernoErros item;
  final CadernoErrosService servico;

  @override
  State<_TelaRevisaoErro> createState() => _TelaRevisaoErroState();
}

class _TelaRevisaoErroState extends State<_TelaRevisaoErro> {
  int? _escolha;
  bool _registrado = false;
  late MotivoErro? _motivo = widget.item.motivo;

  ItemCadernoErros get item => widget.item;

  Future<void> _responder(int i) async {
    if (_registrado) return;
    setState(() {
      _escolha = i;
      _registrado = true;
    });
    await widget.servico.revisar(
      item.id,
      acertou: i == item.gabarito,
      resposta: i,
    );
  }

  @override
  Widget build(BuildContext context) {
    const letras = 'ABCDEFGHIJ';
    final alternativas = item.alternativas;
    final comentario = (item.dados['comentario'] ?? '').toString();
    return Scaffold(
      appBar: AppBar(title: const Text('Revisar questão')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            [
              if (item.banca.isNotEmpty) item.banca,
              if (item.materia.isNotEmpty) item.materia,
              if (item.topico.isNotEmpty) item.topico,
              '${item.erros} erro(s)',
            ].join(' · '),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          SelectableText(item.enunciado, style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 16),
          for (var i = 0; i < alternativas.length; i++)
            Card(
              color: !_registrado
                  ? null
                  : i == item.gabarito
                  ? Colors.green.withValues(alpha: 0.15)
                  : i == _escolha
                  ? Colors.red.withValues(alpha: 0.15)
                  : null,
              child: ListTile(
                leading: CircleAvatar(radius: 14, child: Text(letras[i])),
                title: Text(alternativas[i]),
                onTap: () => _responder(i),
              ),
            ),
          if (alternativas.isEmpty && !_registrado)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _responder(-1),
                    child: const Text('Errei'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: () => _responder(item.gabarito),
                    child: const Text('Acertei'),
                  ),
                ),
              ],
            ),
          if (_registrado) ...[
            const SizedBox(height: 8),
            Text(
              _escolha == item.gabarito
                  ? 'Acertou! A questão volta mais tarde '
                        '(${acertosParaArquivar - item.acertosSeguidos - 1 <= 0 ? 'e sai do caderno' : 'mais ${acertosParaArquivar - item.acertosSeguidos - 1} acerto(s) para arquivar'}).'
                  : 'Errou de novo: a questão volta amanhã.',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            if (comentario.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(comentario),
            ],
          ],
          const Divider(height: 32),
          const Text(
            'Por que errei?',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final m in MotivoErro.values)
                ChoiceChip(
                  label: Text(m.rotulo),
                  selected: _motivo == m,
                  onSelected: (sel) async {
                    setState(() => _motivo = sel ? m : null);
                    await widget.servico.atualizar(
                      item.id,
                      motivo: sel ? m : null,
                      limparMotivo: !sel,
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.style_outlined),
                label: Text(
                  item.flashcardId == null
                      ? 'Virar flashcard'
                      : 'Já é flashcard',
                ),
                onPressed: item.flashcardId != null
                    ? null
                    : () async {
                        await widget.servico.virarFlashcard(item.id);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Flashcard criado no baralho "Caderno de erros".',
                            ),
                          ),
                        );
                      },
              ),
              OutlinedButton.icon(
                icon: Icon(
                  item.arquivado
                      ? Icons.unarchive_outlined
                      : Icons.archive_outlined,
                ),
                label: Text(item.arquivado ? 'Desarquivar' : 'Arquivar'),
                onPressed: () async {
                  await widget.servico.atualizar(
                    item.id,
                    arquivado: !item.arquivado,
                  );
                  if (context.mounted) Navigator.pop(context);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

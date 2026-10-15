import 'package:flutter/material.dart';

import 'admin_view_model.dart';

class EditaisPage extends StatefulWidget {
  const EditaisPage({super.key, required this.viewModel});

  final AdminViewModel viewModel;

  @override
  State<EditaisPage> createState() => _EditaisPageState();
}

class _EditaisPageState extends State<EditaisPage> {
  final _formKey = GlobalKey<FormState>();
  final _controllers = <String, TextEditingController>{
    for (final key in <String>[
      'titulo',
      'orgao',
      'banca',
      'cargo',
      'ano',
      'salario',
      'materias',
      'descricao',
      'pasta',
      'arquivo',
      'imagem',
    ])
      key: TextEditingController(),
  };
  final _buscaController = TextEditingController();
  bool _premium = false;
  bool _saving = false;

  /// Id do edital em edição, ou `null` quando o formulário está em modo de
  /// cadastro (criação). Editar preserva o id original via PUT, mesmo que
  /// o título mude.
  String? _editingId;

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _buscaController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final dados = <String, Object?>{
      for (final entry in _controllers.entries)
        entry.key: entry.value.text.trim(),
      'premium': _premium,
    };
    final editingId = _editingId;
    if (editingId != null) {
      await widget.viewModel.editarEdital(editingId, dados);
    } else {
      await widget.viewModel.salvarEdital(dados);
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (widget.viewModel.state.errorMessage == null) {
      _cancelarEdicao();
    }
  }

  void _cancelarEdicao() {
    _formKey.currentState?.reset();
    for (final controller in _controllers.values) {
      controller.clear();
    }
    setState(() {
      _premium = false;
      _editingId = null;
    });
  }

  void _editar(Map<String, Object?> edital) {
    for (final entry in _controllers.entries) {
      entry.value.text = (edital[entry.key] as String?) ?? '';
    }
    setState(() {
      _premium = edital['premium'] == true;
      _editingId = edital['id'] as String?;
    });
  }

  @override
  Widget build(BuildContext context) {
    final busca = _buscaController.text.trim().toLowerCase();
    final editais = busca.isEmpty
        ? widget.viewModel.state.editais
        : widget.viewModel.state.editais.where((edital) {
            return <String>['titulo', 'orgao', 'cargo'].any(
              (campo) => ((edital[campo] as String?) ?? '')
                  .toLowerCase()
                  .contains(busca),
            );
          }).toList();
    final editando = _editingId != null;
    return RefreshIndicator(
      onRefresh: widget.viewModel.loadEditais,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text(
            editando ? 'Editar edital' : 'Cadastrar edital',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Form(
            key: _formKey,
            child: Column(
              children: <Widget>[
                _field('titulo', 'Título', required: true),
                _field('orgao', 'Órgão'),
                _field('banca', 'Banca'),
                _field('cargo', 'Cargo'),
                _field('ano', 'Ano', numeric: true),
                _field('salario', 'Salário'),
                _field(
                  'materias',
                  'Matérias / conteúdo programático',
                  maxLines: 3,
                ),
                _field('descricao', 'Descrição', maxLines: 3),
                _field('pasta', 'Pasta', required: true),
                _field('arquivo', 'Arquivo'),
                _field('imagem', 'Imagem'),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Edital premium'),
                  value: _premium,
                  onChanged: (value) => setState(() => _premium = value),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    if (editando)
                      TextButton(
                        onPressed: _saving ? null : _cancelarEdicao,
                        child: const Text('Cancelar edição'),
                      ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: Icon(
                        editando
                            ? Icons.save_outlined
                            : Icons.add_circle_outline,
                      ),
                      label: Text(
                        _saving
                            ? 'Salvando...'
                            : (editando ? 'Salvar edição' : 'Cadastrar edital'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 32),
          Row(
            children: <Widget>[
              Text(
                'Editais cadastrados',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Atualizar editais',
                onPressed: widget.viewModel.loadEditais,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _buscaController,
            decoration: const InputDecoration(
              labelText: 'Buscar por título, órgão ou cargo',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          if (editais.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                busca.isEmpty
                    ? 'Nenhum edital cadastrado.'
                    : 'Nenhum edital corresponde à busca.',
              ),
            )
          else
            ...editais.map(
              (edital) => _EditalCard(
                edital: edital,
                viewModel: widget.viewModel,
                onEditar: () => _editar(edital),
              ),
            ),
        ],
      ),
    );
  }

  Widget _field(
    String key,
    String label, {
    bool required = false,
    bool numeric = false,
    int maxLines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextFormField(
      controller: _controllers[key],
      maxLines: maxLines,
      keyboardType: numeric ? TextInputType.number : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      validator: required
          ? (value) =>
                value == null || value.trim().isEmpty ? 'Informe $label.' : null
          : null,
    ),
  );
}

class _EditalCard extends StatelessWidget {
  const _EditalCard({
    required this.edital,
    required this.viewModel,
    required this.onEditar,
  });

  final Map<String, Object?> edital;
  final AdminViewModel viewModel;
  final VoidCallback onEditar;

  @override
  Widget build(BuildContext context) {
    final id = edital['id'] as String?;
    return Card(
      child: ListTile(
        title: Text((edital['titulo'] as String?) ?? 'Edital sem título'),
        subtitle: Text(id ?? ''),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            IconButton(
              tooltip: 'Editar edital',
              onPressed: onEditar,
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: 'Excluir edital',
              onPressed: id == null ? null : () => _confirmDelete(context, id),
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir edital?'),
        content: const Text('Esta ação remove o edital cadastrado.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmed == true) await viewModel.excluirEdital(id);
  }
}

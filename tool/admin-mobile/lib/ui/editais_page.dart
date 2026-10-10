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
      'descricao',
      'pasta',
      'arquivo',
      'imagem',
    ])
      key: TextEditingController(),
  };
  bool _premium = false;
  bool _saving = false;

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    await widget.viewModel.salvarEdital(<String, Object?>{
      for (final entry in _controllers.entries)
        entry.key: entry.value.text.trim(),
      'premium': _premium,
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (widget.viewModel.state.errorMessage == null) {
      _formKey.currentState!.reset();
      for (final controller in _controllers.values) {
        controller.clear();
      }
      setState(() => _premium = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editais = widget.viewModel.state.editais;
    return RefreshIndicator(
      onRefresh: widget.viewModel.loadEditais,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text(
            'Cadastrar edital',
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
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: const Icon(Icons.add_circle_outline),
                    label: Text(
                      _saving ? 'Cadastrando...' : 'Cadastrar edital',
                    ),
                  ),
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
          if (editais.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text('Nenhum edital cadastrado.'),
            )
          else
            ...editais.map(
              (edital) =>
                  _EditalCard(edital: edital, viewModel: widget.viewModel),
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
  const _EditalCard({required this.edital, required this.viewModel});

  final Map<String, Object?> edital;
  final AdminViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final id = edital['id'] as String?;
    return Card(
      child: ListTile(
        title: Text((edital['titulo'] as String?) ?? 'Edital sem título'),
        subtitle: Text(id ?? ''),
        trailing: IconButton(
          tooltip: 'Excluir edital',
          onPressed: id == null ? null : () => _confirmDelete(context, id),
          icon: const Icon(Icons.delete_outline),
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

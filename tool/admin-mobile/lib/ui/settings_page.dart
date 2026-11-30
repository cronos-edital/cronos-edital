import 'package:flutter/material.dart';

import 'admin_view_model.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.viewModel});

  final AdminViewModel viewModel;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _formKey = GlobalKey<FormState>();
  final _values = <String, Object?>{};
  Map<String, Object?>? _loadedSettings;

  @override
  void initState() {
    super.initState();
    _replaceValues(widget.viewModel.state.settings);
  }

  void _replaceValues(Map<String, Object?> settings) {
    _values
      ..clear()
      ..addAll(settings);
    _loadedSettings = settings;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    await widget.viewModel.salvarConfiguracoes(
      Map<String, Object?>.from(_values),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!identical(_loadedSettings, widget.viewModel.state.settings)) {
      _replaceValues(widget.viewModel.state.settings);
    }
    return RefreshIndicator(
      onRefresh: widget.viewModel.loadSettings,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                'Configurações',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Recarregar configurações',
                onPressed: widget.viewModel.loadSettings,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Form(
            key: _formKey,
            child: Column(
              children: <Widget>[
                _textField('nomeSite', 'Nome do site'),
                _textField('descricao', 'Descrição', maxLines: 3),
                _textField('contatoEmail', 'E-mail de contato'),
                _textField('whatsapp', 'WhatsApp'),
                _textField('rodape', 'Rodapé', maxLines: 2),
                _textField('aviso', 'Aviso', maxLines: 2),
                _textField(
                  'tempoSessaoHoras',
                  'Duração da sessão (horas)',
                  numeric: true,
                  // Mesma faixa de `ConfiguracoesSite` na licenciadora.
                  validator: (value) {
                    final hours = int.tryParse(value?.trim() ?? '');
                    return hours == null || hours < 1 || hours > 168
                        ? 'Informe de 1 a 168 horas.'
                        : null;
                  },
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('Salvar configurações'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _textField(
    String key,
    String label, {
    bool numeric = false,
    int maxLines = 1,
    FormFieldValidator<String>? validator,
  }) {
    final initial = _values[key];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextFormField(
        initialValue: initial?.toString() ?? '',
        maxLines: maxLines,
        keyboardType: numeric ? TextInputType.number : TextInputType.text,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        validator: validator,
        onChanged: (value) =>
            _values[key] = numeric ? (int.tryParse(value) ?? 0) : value,
      ),
    );
  }
}

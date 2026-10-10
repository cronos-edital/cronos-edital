import 'package:flutter/material.dart';

import 'admin_view_model.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.viewModel});

  final AdminViewModel viewModel;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const _planLabels = <String, String>{
    '30': '30 dias',
    '60': '60 dias',
    '90': '90 dias',
    '180': '180 dias',
    '365': '365 dias',
    'vitalicio': 'Vitalício',
  };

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
                _activePlans(),
                _defaultPlan(),
                _switch('liberacaoAutomatica', 'Liberação automática'),
                _switch('manutencao', 'Modo de manutenção'),
                _switch('permitirAutoCadastro', 'Permitir autocadastro'),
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

  Widget _switch(String key, String label) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    value: _values[key] == true,
    onChanged: (value) => setState(() => _values[key] = value),
  );

  Widget _activePlans() {
    final stored = _values['planosAtivos'];
    final selected = (stored is List ? stored : const <Object?>[])
        .map((value) => value?.toString() ?? 'vitalicio')
        .toSet();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text('Planos ativos'),
          Wrap(
            spacing: 8,
            children: _planLabels.entries.map((entry) {
              return FilterChip(
                label: Text(entry.value),
                selected: selected.contains(entry.key),
                onSelected: (enabled) => setState(() {
                  if (enabled) {
                    selected.add(entry.key);
                  } else {
                    selected.remove(entry.key);
                  }
                  _values['planosAtivos'] = selected
                      .map<Object?>(
                        (value) =>
                            value == 'vitalicio' ? null : int.parse(value),
                      )
                      .toList();
                }),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _defaultPlan() {
    final current = _values['diasPadraoPlano'];
    final selected = current == null ? 'vitalicio' : current.toString();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DropdownButtonFormField<String>(
        initialValue: _planLabels.containsKey(selected)
            ? selected
            : 'vitalicio',
        decoration: const InputDecoration(
          labelText: 'Plano padrão',
          border: OutlineInputBorder(),
        ),
        items: _planLabels.entries
            .map(
              (entry) => DropdownMenuItem<String>(
                value: entry.key,
                child: Text(entry.value),
              ),
            )
            .toList(),
        onChanged: (value) => _values['diasPadraoPlano'] = value == 'vitalicio'
            ? null
            : int.tryParse(value ?? ''),
      ),
    );
  }
}

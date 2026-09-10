import 'package:flutter/material.dart';

class ConfiguracaoDataProva {
  final bool preEdital;
  final DateTime? dataProva;

  const ConfiguracaoDataProva({required this.preEdital, this.dataProva});
}

class ConfigurarDataDialog extends StatefulWidget {
  final bool preEditalInicial;
  final DateTime? dataProvaInicial;

  const ConfigurarDataDialog({
    super.key,
    required this.preEditalInicial,
    this.dataProvaInicial,
  });

  static Future<ConfiguracaoDataProva?> show(
    BuildContext context, {
    required bool preEditalInicial,
    DateTime? dataProvaInicial,
  }) {
    return showDialog<ConfiguracaoDataProva>(
      context: context,
      builder: (_) => ConfigurarDataDialog(
        preEditalInicial: preEditalInicial,
        dataProvaInicial: dataProvaInicial,
      ),
    );
  }

  @override
  State<ConfigurarDataDialog> createState() => _ConfigurarDataDialogState();
}

class _ConfigurarDataDialogState extends State<ConfigurarDataDialog> {
  late bool _preEdital;
  DateTime? _dataProva;

  @override
  void initState() {
    super.initState();
    _preEdital = widget.preEditalInicial;
    _dataProva = widget.dataProvaInicial;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Configurar Data da Prova'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SwitchListTile(
            title: const Text('Modo Pré-Edital'),
            subtitle: const Text('Sem data de prova definida'),
            value: _preEdital,
            onChanged: (valor) => setState(() => _preEdital = valor),
          ),
          const SizedBox(height: 12),
          if (!_preEdital)
            OutlinedButton.icon(
              icon: const Icon(Icons.calendar_today),
              label: Text(
                _dataProva == null
                    ? 'Selecionar Data da Prova'
                    : 'Data: ${_dataProva!.toIso8601String().substring(0, 10)}',
              ),
              onPressed: _selecionarData,
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(
            context,
            ConfiguracaoDataProva(
              preEdital: _preEdital,
              dataProva: _preEdital ? null : _dataProva,
            ),
          ),
          child: const Text('Salvar'),
        ),
      ],
    );
  }

  Future<void> _selecionarData() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dataProva ?? DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => _dataProva = picked);
    }
  }
}

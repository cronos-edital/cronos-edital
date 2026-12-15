import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../servicos/offline_license.dart';

/// Chave Pix do emissor da licença, exibida na tela de ativação para que o
/// usuário possa pagar antes de pedir a licença. Não é segredo: é uma chave
/// Pix pública, feita para ser compartilhada com quem for pagar.
const _pixChave = 'frahcoutinho@hotmail.com.br';
const _pixTitular = 'Francisco Henrique Almeida Coutinho';
const _pixMensal = 'R\$ 15,00/mês';
const _pixAnual = 'R\$ 150,00/ano';

class OfflineLicenseSheet extends StatefulWidget {
  const OfflineLicenseSheet({super.key, this.service});

  /// Serviço usado para gerar o código do aparelho e ativar a licença.
  /// Null usa o singleton real; os testes injetam um serviço de teste aqui.
  final OfflineLicenseService? service;

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const OfflineLicenseSheet(),
    );
  }

  @override
  State<OfflineLicenseSheet> createState() => _OfflineLicenseSheetState();
}

class _OfflineLicenseSheetState extends State<OfflineLicenseSheet> {
  final TextEditingController _licenseController = TextEditingController();
  OfflineLicenseService get _service =>
      widget.service ?? OfflineLicenseService.instance;
  late final Future<String> _deviceCode = _service.deviceCode();
  bool _activating = false;
  String? _error;

  @override
  void dispose() {
    _licenseController.dispose();
    super.dispose();
  }

  Future<void> _activate() async {
    setState(() {
      _activating = true;
      _error = null;
    });
    final active = await _service.activate(_licenseController.text);
    if (!mounted) return;
    if (active) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _activating = false;
      _error = 'Licença inválida, expirada ou de outro dispositivo.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Ativar licença',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              const Text(
                'Informe este código ao emissor da licença. Depois cole a licença assinada abaixo.',
              ),
              const SizedBox(height: 12),
              FutureBuilder<String>(
                future: _deviceCode,
                builder: (context, snapshot) => SelectableText(
                  snapshot.data ?? 'Gerando código…',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(height: 16),
              _PixSection(),
              const SizedBox(height: 20),
              TextField(
                controller: _licenseController,
                enabled: !_activating,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: 'Licença assinada',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _activating ? null : _activate,
                child: _activating
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Ativar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mostra a chave Pix, o titular e os valores dos planos, com um botão para
/// copiar a chave. Fica acima do campo de licença: o usuário paga primeiro e
/// depois pede (ou já recebe) a licença assinada.
class _PixSection extends StatelessWidget {
  const _PixSection();

  Future<void> _copiarChave(BuildContext context) async {
    await Clipboard.setData(const ClipboardData(text: _pixChave));
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Chave Pix copiada.')));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Pagar com Pix', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Text('Mensal: $_pixMensal   ·   Anual: $_pixAnual'),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SelectableText(
                      _pixChave,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      _pixTitular,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Copiar chave Pix',
                icon: const Icon(Icons.copy_rounded),
                onPressed: () => _copiarChave(context),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Pague o valor do plano escolhido e envie o comprovante junto com o '
            'código do aparelho acima para liberar a licença.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

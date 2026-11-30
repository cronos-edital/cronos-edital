import 'package:flutter/material.dart';

import '../servicos/offline_license.dart';

class OfflineLicenseSheet extends StatefulWidget {
  const OfflineLicenseSheet({super.key, this.service});

  /// Serviço usado na ativação; `null` usa [OfflineLicenseService.instance].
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
  late final OfflineLicenseService _service =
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

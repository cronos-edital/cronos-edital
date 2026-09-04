import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../servicos/licenca_service.dart';

/// Tela exibida quando o app ainda não tem uma licença válida instalada.
/// Mostra o hash do dispositivo (para o usuário enviar ao desenvolvedor) e
/// um campo para colar o código de licença recebido de volta.
class TelaLicenca extends StatefulWidget {
  final VoidCallback aoLiberar;

  const TelaLicenca({super.key, required this.aoLiberar});

  @override
  State<TelaLicenca> createState() => _TelaLicencaState();
}

class _TelaLicencaState extends State<TelaLicenca> {
  String _hashDispositivo = '';
  bool _carregandoHash = true;
  final _licencaController = TextEditingController();
  bool _validando = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregarHash();
  }

  Future<void> _carregarHash() async {
    final hash = await LicencaService.obterHashDispositivo();
    if (mounted) {
      setState(() {
        _hashDispositivo = hash;
        _carregandoHash = false;
      });
    }
  }

  Future<void> _copiarHash() async {
    await Clipboard.setData(ClipboardData(text: _hashDispositivo));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Código do dispositivo copiado!')),
      );
    }
  }

  Future<void> _validar() async {
    final codigo = _licencaController.text.trim();
    if (codigo.isEmpty) {
      setState(() => _erro = 'Cole o código de licença recebido.');
      return;
    }

    setState(() {
      _validando = true;
      _erro = null;
    });

    final valida = await LicencaService.validarLicenca(codigo);

    if (!mounted) return;

    if (valida) {
      widget.aoLiberar();
    } else {
      setState(() {
        _validando = false;
        _erro = 'Código de licença inválido para este dispositivo, ou expirado. Confira se copiou certinho.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.lock_outline, size: 56, color: Colors.blueAccent),
                const SizedBox(height: 16),
                const Text('Ative seu app', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
                const SizedBox(height: 8),
                const Text(
                  'Este app precisa de uma licença para este dispositivo. Envie o código abaixo para receber sua licença.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Colors.grey),
                ),
                const SizedBox(height: 28),

                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Theme.of(context).dividerColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('SEU CÓDIGO DE DISPOSITIVO', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 1)),
                      const SizedBox(height: 8),
                      _carregandoHash
                          ? const Center(child: Padding(padding: EdgeInsets.symmetric(vertical: 12), child: CircularProgressIndicator(strokeWidth: 2)))
                          : Row(
                              children: [
                                Expanded(
                                  child: SelectableText(
                                    _hashDispositivo,
                                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontFamily: 'monospace', letterSpacing: 1),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.copy, size: 20),
                                  tooltip: 'Copiar',
                                  onPressed: _copiarHash,
                                ),
                              ],
                            ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                TextField(
                  controller: _licencaController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Código de licença',
                    hintText: 'Cole aqui o código recebido',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (_erro != null) ...[
                  const SizedBox(height: 8),
                  Text(_erro!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _validando ? null : _validar,
                    style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                    child: _validando
                        ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Ativar'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
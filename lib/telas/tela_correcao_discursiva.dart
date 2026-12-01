import 'package:flutter/material.dart';

import '../servicos/premium_gate.dart';
import '../servicos/premium_servidor.dart';
import '../widgets/paywall_sheet.dart';

const String kAvisoCorrecaoIa =
    'Estimativa gerada por IA. Não substitui a correção oficial da banca.';

/// Correção de discursivas por IA (#35).
class TelaCorrecaoDiscursiva extends StatefulWidget {
  const TelaCorrecaoDiscursiva({super.key, this.servidor});

  final PremiumServidor? servidor;

  @override
  State<TelaCorrecaoDiscursiva> createState() => _TelaCorrecaoDiscursivaState();
}

class _TelaCorrecaoDiscursivaState extends State<TelaCorrecaoDiscursiva> {
  late final PremiumServidor _servidor = widget.servidor ?? PremiumServidor();
  final _enunciado = TextEditingController();
  final _resposta = TextEditingController();
  final _criterios = TextEditingController();
  bool _enviando = false;
  String? _erro;
  Map<String, dynamic>? _resultado;

  @override
  void dispose() {
    _enunciado.dispose();
    _resposta.dispose();
    _criterios.dispose();
    super.dispose();
  }

  Future<void> _corrigir() async {
    if (_enunciado.text.trim().length < 10 ||
        _resposta.text.trim().length < 50) {
      setState(() {
        _erro =
            'Informe o enunciado e uma resposta com pelo menos 50 caracteres.';
      });
      return;
    }
    setState(() {
      _enviando = true;
      _erro = null;
      _resultado = null;
    });
    try {
      final resultado = await _servidor.enviar('/api/premium/correcao', {
        'enunciado': _enunciado.text.trim(),
        'resposta': _resposta.text.trim(),
        'criterios': _criterios.text.trim(),
      }, tempo: const Duration(seconds: 130));
      if (mounted) setState(() => _resultado = resultado);
    } on ErroPremiumServidor catch (erro) {
      if (mounted) setState(() => _erro = erro.mensagem);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Widget _campo(
    TextEditingController controle,
    String rotulo,
    int maximo,
    int linhas,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: controle,
      maxLength: maximo,
      minLines: linhas,
      maxLines: linhas * 3,
      decoration: InputDecoration(
        labelText: rotulo,
        alignLabelWithHint: true,
        border: const OutlineInputBorder(),
      ),
    ),
  );

  List<Widget> _lista(String titulo, Object? itens) => [
    const SizedBox(height: 12),
    Text(titulo, style: const TextStyle(fontWeight: FontWeight.bold)),
    if (itens is List)
      for (final item in itens) Text('• $item'),
  ];

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: PremiumGate.instance.premiumNotifier,
      builder: (context, premium, _) => Scaffold(
        appBar: AppBar(title: const Text('Correção de discursiva')),
        body: !premium
            ? Center(
                child: FilledButton(
                  onPressed: () => PaywallSheet.show(context),
                  child: const Text('Assinar Premium'),
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    kAvisoCorrecaoIa,
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Os textos abaixo são enviados ao nosso servidor e à '
                    'fornecedora do modelo de IA. Não inclua dados pessoais. '
                    'Há um limite mensal de correções por licença.',
                  ),
                  const SizedBox(height: 16),
                  _campo(_enunciado, 'Enunciado', 5000, 2),
                  _campo(_resposta, 'Sua resposta', 15000, 6),
                  _campo(_criterios, 'Espelho da banca (opcional)', 8000, 2),
                  FilledButton(
                    onPressed: _enviando ? null : _corrigir,
                    child: Text(
                      _enviando ? 'Corrigindo...' : 'Enviar para correção',
                    ),
                  ),
                  if (_erro != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        _erro!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  if (_resultado case final resultado?) ...[
                    const Divider(height: 32),
                    Text(
                      'Nota estimada: ${resultado['nota']} de 10',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const Text(kAvisoCorrecaoIa),
                    const SizedBox(height: 8),
                    Text('${resultado['resumo'] ?? ''}'),
                    ..._lista('Pontos fortes', resultado['pontosFortes']),
                    ..._lista('O que melhorar', resultado['melhorias']),
                    const SizedBox(height: 12),
                    Text(
                      'Correções restantes neste mês: ${resultado['restantes']}',
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

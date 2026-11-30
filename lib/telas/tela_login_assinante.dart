import 'package:flutter/material.dart';

import '../servicos/assinante_service.dart';
import '../servicos/offline_license.dart';
import '../widgets/links_legais.dart';

/// Entrada da conta de assinante.
///
/// O painel devolve a licença Ed25519 do dispositivo; o aplicativo verifica a
/// assinatura localmente. Nenhum estado do painel concede Premium sozinho.
class TelaLoginAssinante extends StatefulWidget {
  const TelaLoginAssinante({super.key});

  /// Devolve `true` quando a licença foi ativada com sucesso.
  static Future<bool?> show(BuildContext context) {
    return Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const TelaLoginAssinante()),
    );
  }

  @override
  State<TelaLoginAssinante> createState() => _TelaLoginAssinanteState();
}

class _TelaLoginAssinanteState extends State<TelaLoginAssinante> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _senhaController = TextEditingController();
  bool _ocupado = false;
  String? _erro;

  @override
  void dispose() {
    _emailController.dispose();
    _senhaController.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    final email = _emailController.text.trim();
    final senha = _senhaController.text;
    if (email.isEmpty || senha.isEmpty) {
      setState(() => _erro = 'Informe e-mail e senha.');
      return;
    }
    setState(() {
      _ocupado = true;
      _erro = null;
    });

    final servico = criarAssinanteService();
    final resultado = await servico.entrarEOuvenir(
      email: email,
      senha: senha,
      deviceCode: await OfflineLicenseService.instance.deviceCode(),
      autorizar: OfflineLicenseService.instance.activate,
    );
    servico.dispose();

    if (!mounted) return;
    if (resultado.ativa) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _ocupado = false;
      _erro = _mensagemPara(resultado);
    });
  }

  /// Cada desfecho tem uma causa diferente, e a mensagem antiga tratava todos
  /// como senha errada — inclusive o caso em que o login funcionou e só falta
  /// o administrador liberar o aparelho.
  String _mensagemPara(ResultadoEntradaAssinante resultado) {
    if (resultado.dispositivoDeOutroUsuario) {
      return 'Este aparelho já está vinculado a outra conta. Entre com a '
          'conta que usa nele.';
    }
    if (resultado.aguardandoLiberacao) {
      return 'Aparelho registrado. Agora aguarde o administrador liberar sua '
          'licença e entre novamente.';
    }
    if (resultado.credenciaisRecusadas) {
      return 'E-mail ou senha não conferem.';
    }
    return 'Não foi possível concluir o acesso. Tente novamente em instantes.';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Entrar como assinante')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Área do assinante',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'Use o e-mail e a senha da sua assinatura. A liberação dos '
                'editais premium depende de uma licença válida para este '
                'dispositivo.',
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _emailController,
                enabled: !_ocupado,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: 'E-mail',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _senhaController,
                enabled: !_ocupado,
                obscureText: true,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: 'Senha',
                ),
                onSubmitted: (_) => _entrar(),
              ),
              if (_erro != null) ...[
                const SizedBox(height: 12),
                Text(
                  _erro!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _ocupado ? null : _entrar,
                child: _ocupado
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Entrar'),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: _ocupado ? null : () => Navigator.of(context).pop(),
                child: const Text('Voltar'),
              ),
              const LinksLegais(),
            ],
          ),
        ),
      ),
    );
  }
}

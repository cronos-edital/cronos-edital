import 'package:flutter/material.dart';

import '../data/remembered_login_store.dart';
import 'admin_view_model.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    required this.viewModel,
    this.rememberedLoginStore,
  });

  final AdminViewModel viewModel;
  final RememberedLoginStore? rememberedLoginStore;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _submitting = false;
  bool _remember = false;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final saved = await widget.rememberedLoginStore?.read();
    if (!mounted || saved == null) return;
    setState(() {
      _email.text = saved.email;
      _password.text = saved.password;
      _remember = true;
    });
  }

  Future<void> _toggleRemember(bool? value) async {
    setState(() => _remember = value ?? false);
    if (!_remember) await widget.rememberedLoginStore?.clear();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _submitting) return;
    final email = _email.text.trim();
    final password = _password.text;
    setState(() => _submitting = true);
    await widget.viewModel.login(email: email, senha: password);
    if (_remember &&
        widget.viewModel.state.status == AdminSessionStatus.authenticated) {
      await widget.rememberedLoginStore?.save(email: email, password: password);
    }
    if (mounted) setState(() => _submitting = false);
  }

  @override
  Widget build(BuildContext context) {
    final error = widget.viewModel.state.errorMessage;
    return Scaffold(
      appBar: AppBar(title: const Text('Administração')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Entrar na administração',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'E-mail',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Informe o e-mail.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _password,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Senha',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => value == null || value.isEmpty
                        ? 'Informe a senha.'
                        : null,
                    onFieldSubmitted: (_) => _submit(),
                  ),
                  CheckboxListTile(
                    value: _remember,
                    onChanged: _toggleRemember,
                    title: const Text('Lembrar-me'),
                    subtitle: const Text(
                      'Guardar e-mail e senha neste aparelho',
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                  ),
                  if (error != null) ...<Widget>[
                    const SizedBox(height: 12),
                    Text(
                      error,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _submitting ? null : _submit,
                    child: Text(_submitting ? 'Entrando...' : 'Entrar'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

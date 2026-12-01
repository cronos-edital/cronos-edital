import 'package:flutter/material.dart';

import '../domain/models.dart';
import 'admin_view_model.dart';

class UsersPage extends StatefulWidget {
  const UsersPage({super.key, required this.viewModel});

  final AdminViewModel viewModel;

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _planDays = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _planDays.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    await widget.viewModel.criarUsuario(
      nome: _name.text.trim(),
      email: _email.text.trim(),
      senha: _password.text,
      planoDias: int.tryParse(_planDays.text.trim()),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (widget.viewModel.state.errorMessage == null) {
      _formKey.currentState!.reset();
      _name.clear();
      _email.clear();
      _password.clear();
      _planDays.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final users = widget.viewModel.state.users;
    return RefreshIndicator(
      onRefresh: widget.viewModel.loadUsers,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Card(
            child: ExpansionTile(
              leading: const Icon(Icons.person_add_alt_1),
              title: const Text('Cadastrar usuário'),
              subtitle: const Text('Crie um novo acesso administrativo.'),
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      children: <Widget>[
                        TextFormField(
                          controller: _name,
                          decoration: const InputDecoration(
                            labelText: 'Nome',
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? 'Informe o nome.'
                              : null,
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'E-mail',
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? 'Informe o e-mail.'
                              : null,
                        ),
                        const SizedBox(height: 8),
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
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _planDays,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Plano em dias (vazio para vitalício)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.icon(
                            onPressed: _saving ? null : _create,
                            icon: const Icon(Icons.person_add_alt_1),
                            label: Text(
                              _saving ? 'Cadastrando...' : 'Salvar usuário',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 32),
          Row(
            children: <Widget>[
              Text('Usuários', style: Theme.of(context).textTheme.titleLarge),
              const Spacer(),
              IconButton(
                tooltip: 'Atualizar usuários',
                onPressed: widget.viewModel.loadUsers,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          if (users.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text('Nenhum usuário cadastrado.'),
            )
          else
            ...users.map(
              (user) => _UserCard(user: user, viewModel: widget.viewModel),
            ),
        ],
      ),
    );
  }
}

class _UserCard extends StatelessWidget {
  const _UserCard({required this.user, required this.viewModel});

  final AdminUser user;
  final AdminViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(user.nome, style: Theme.of(context).textTheme.titleMedium),
            Text(user.email),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Usuário ativo'),
              value: user.ativo,
              onChanged: (active) =>
                  viewModel.ativarUsuario(user.id, ativo: active),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                OutlinedButton.icon(
                  onPressed: () => _editUser(context, user, viewModel),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Editar'),
                ),
                OutlinedButton.icon(
                  onPressed: () => viewModel.liberarDispositivo(user.id),
                  icon: const Icon(Icons.phonelink_erase_outlined),
                  label: const Text('Liberar dispositivo'),
                ),
                if (user.liberado)
                  OutlinedButton.icon(
                    onPressed: () => _renew(context, user, viewModel),
                    icon: const Icon(Icons.autorenew),
                    label: const Text('Renovar licença'),
                  ),
                OutlinedButton.icon(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (context) =>
                        _DeviceDialog(user: user, viewModel: viewModel),
                  ),
                  icon: const Icon(Icons.swap_horiz),
                  label: const Text('Trocar dispositivo'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _renew(
  BuildContext context,
  AdminUser user,
  AdminViewModel viewModel,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Renovar licença'),
      content: Text(
        'Emitir um código novo para ${user.nome}? O código atual deixa de '
        'valer.',
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Renovar'),
        ),
      ],
    ),
  );
  if (confirmed == true) await viewModel.renovarLicenca(user.id);
}

class _DeviceDialog extends StatefulWidget {
  const _DeviceDialog({required this.user, required this.viewModel});

  final AdminUser user;
  final AdminViewModel viewModel;

  @override
  State<_DeviceDialog> createState() => _DeviceDialogState();
}

class _DeviceDialogState extends State<_DeviceDialog> {
  final _code = TextEditingController();
  var _saving = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final code = _code.text.trim().toUpperCase();
    // Mesmo formato aceito pelo servidor.
    if (!RegExp(r'^[A-Z0-9_-]{22}$').hasMatch(code)) {
      setState(() => _error = 'O código tem 22 caracteres.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    await widget.viewModel.trocarDispositivo(widget.user.id, deviceCode: code);
    if (!mounted) return;
    final error = widget.viewModel.state.errorMessage;
    if (error == null) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      _saving = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Trocar dispositivo'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const Text('A licença do aparelho atual será revogada.'),
        TextField(
          controller: _code,
          decoration: InputDecoration(
            labelText: 'Código do novo dispositivo',
            errorText: _error,
          ),
        ),
      ],
    ),
    actions: <Widget>[
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: const Text('Trocar'),
      ),
    ],
  );
}

Future<void> _editUser(
  BuildContext context,
  AdminUser user,
  AdminViewModel viewModel,
) => showDialog<void>(
  context: context,
  builder: (context) => _EditUserDialog(user: user, viewModel: viewModel),
);

/// Diálogo de edição. Os controladores pertencem ao `State` e são descartados
/// no `dispose`, depois da animação de saída; descartá-los logo que o
/// `showDialog` retorna derruba os campos que ainda estão sendo desenhados.
class _EditUserDialog extends StatefulWidget {
  const _EditUserDialog({required this.user, required this.viewModel});

  final AdminUser user;
  final AdminViewModel viewModel;

  @override
  State<_EditUserDialog> createState() => _EditUserDialogState();
}

class _EditUserDialogState extends State<_EditUserDialog> {
  static const _vitalicio = 'vitalicio';

  late final _name = TextEditingController(text: widget.user.nome);
  late final _email = TextEditingController(text: widget.user.email);
  final _password = TextEditingController();
  late var _plan = _planKey(widget.user.planoDias);
  late var _active = widget.user.ativo;
  var _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  static String _planKey(int? days) => days?.toString() ?? _vitalicio;

  static String _planLabel(String key) =>
      key == _vitalicio ? 'Vitalício' : '$key dias';

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    await widget.viewModel.atualizarUsuario(
      widget.user.id,
      nome: _name.text.trim(),
      email: _email.text.trim(),
      senha: _password.text.isEmpty ? null : _password.text,
      // Sempre enviado: o servidor grava vitalício quando o plano falta.
      planoDias: _plan == _vitalicio ? null : int.parse(_plan),
      ativo: _active,
    );
    if (!mounted) return;
    final error = widget.viewModel.state.errorMessage;
    if (error == null) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      _saving = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    // Um plano antigo fora da lista atual continua visível como opção, para
    // salvar outros campos sem trocar o plano do assinante sem querer.
    final plans = <String>{
      ...planosPermitidos.map(_planKey),
      _planKey(widget.user.planoDias),
    };
    return AlertDialog(
      title: const Text('Editar usuário'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Nome'),
            ),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'E-mail'),
            ),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Nova senha (opcional)',
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _plan,
              decoration: const InputDecoration(labelText: 'Plano'),
              items: plans
                  .map(
                    (key) => DropdownMenuItem<String>(
                      value: key,
                      child: Text(_planLabel(key)),
                    ),
                  )
                  .toList(),
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _plan = value ?? _plan),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Ativo'),
              value: _active,
              onChanged: (value) => setState(() => _active = value),
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Salvando...' : 'Salvar'),
        ),
      ],
    );
  }
}

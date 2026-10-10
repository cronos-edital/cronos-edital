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
          Text(
            'Cadastrar usuário',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Form(
            key: _formKey,
            child: Column(
              children: <Widget>[
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: 'Nome',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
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
                  validator: (value) => value == null || value.trim().isEmpty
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
                      _saving ? 'Cadastrando...' : 'Cadastrar usuário',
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
                OutlinedButton.icon(
                  onPressed: viewModel.state.editais.isEmpty
                      ? null
                      : () => _sendNotification(context, user, viewModel),
                  icon: const Icon(Icons.send_outlined),
                  label: const Text('Notificar edital'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _editUser(
  BuildContext context,
  AdminUser user,
  AdminViewModel viewModel,
) async {
  final name = TextEditingController(text: user.nome);
  final email = TextEditingController(text: user.email);
  final password = TextEditingController();
  final planDays = TextEditingController();
  var active = user.ativo;
  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Editar usuário'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Nome'),
              ),
              TextField(
                controller: email,
                decoration: const InputDecoration(labelText: 'E-mail'),
              ),
              TextField(
                controller: password,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Nova senha (opcional)',
                ),
              ),
              TextField(
                controller: planDays,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Plano em dias (opcional)',
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Ativo'),
                value: active,
                onChanged: (value) => setState(() => active = value),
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
            onPressed: () async {
              await viewModel.atualizarUsuario(
                user.id,
                nome: name.text.trim(),
                email: email.text.trim(),
                senha: password.text.isEmpty ? null : password.text,
                planoDias: int.tryParse(planDays.text.trim()),
                ativo: active,
              );
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    ),
  );
  name.dispose();
  email.dispose();
  password.dispose();
  planDays.dispose();
}

Future<void> _sendNotification(
  BuildContext context,
  AdminUser user,
  AdminViewModel viewModel,
) async {
  String selected = viewModel.state.editais.first['id'] as String? ?? '';
  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text('Notificar ${user.nome}'),
        content: DropdownButtonFormField<String>(
          initialValue: selected,
          decoration: const InputDecoration(labelText: 'Edital'),
          items: viewModel.state.editais
              .where((edital) => edital['id'] is String)
              .map(
                (edital) => DropdownMenuItem<String>(
                  value: edital['id'] as String,
                  child: Text(
                    (edital['titulo'] as String?) ?? edital['id'] as String,
                  ),
                ),
              )
              .toList(),
          onChanged: (value) => setState(() => selected = value ?? selected),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: selected.isEmpty
                ? null
                : () async {
                    await viewModel.enviarNotificacaoEdital(
                      user.id,
                      editalId: selected,
                    );
                    if (context.mounted) Navigator.pop(context);
                  },
            child: const Text('Enviar'),
          ),
        ],
      ),
    ),
  );
}

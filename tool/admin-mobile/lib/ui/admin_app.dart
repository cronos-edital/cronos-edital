import 'package:flutter/material.dart';

import '../data/remembered_login_store.dart';
import 'admin_view_model.dart';
import 'editais_candidatos_page.dart';
import 'editais_page.dart';
import 'login_page.dart';
import 'premium_editais_page.dart';
import 'settings_page.dart';
import 'users_page.dart';

class AdminApp extends StatefulWidget {
  const AdminApp({
    super.key,
    required this.viewModel,
    this.rememberedLoginStore,
  });

  final AdminViewModel viewModel;
  final RememberedLoginStore? rememberedLoginStore;

  @override
  State<AdminApp> createState() => _AdminAppState();
}

class _AdminAppState extends State<AdminApp> {
  @override
  void initState() {
    super.initState();
    widget.viewModel.initialize();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cronos Editais Administração',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: ListenableBuilder(
        listenable: widget.viewModel,
        builder: (context, _) {
          final state = widget.viewModel.state;
          return switch (state.status) {
            AdminSessionStatus.loading => const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            ),
            AdminSessionStatus.unauthenticated => LoginPage(
              viewModel: widget.viewModel,
              rememberedLoginStore: widget.rememberedLoginStore,
            ),
            AdminSessionStatus.authenticated => _AdminHome(
              viewModel: widget.viewModel,
            ),
          };
        },
      ),
    );
  }
}

class _AdminHome extends StatefulWidget {
  const _AdminHome({required this.viewModel});

  final AdminViewModel viewModel;

  @override
  State<_AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<_AdminHome> {
  var _selectedIndex = 0;

  static const _titles = <String>[
    'Usuários',
    'Fila de Editais',
    'Premium',
    'Configurações',
  ];

  void _openEditaisManagement() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('Gerenciar editais')),
          body: EditaisPage(viewModel: widget.viewModel),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.viewModel.state;
    final pages = <Widget>[
      UsersPage(viewModel: widget.viewModel),
      EditaisCandidatosPage(viewModel: widget.viewModel),
      PremiumEditaisPage(viewModel: widget.viewModel),
      SettingsPage(viewModel: widget.viewModel),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_selectedIndex]),
        actions: <Widget>[
          if (_selectedIndex == 1)
            IconButton(
              tooltip: 'Atualizar fila',
              onPressed: widget.viewModel.loadEditaisCandidatos,
              icon: const Icon(Icons.refresh),
            ),
          if (_selectedIndex == 2)
            IconButton(
              tooltip: 'Gerenciar editais',
              onPressed: _openEditaisManagement,
              icon: const Icon(Icons.edit_note_outlined),
            ),
          IconButton(
            tooltip: 'Sair',
            onPressed: widget.viewModel.logout,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (state.errorMessage != null || state.noticeMessage != null)
            _FeedbackBanner(
              message: state.errorMessage ?? state.noticeMessage!,
              isError: state.errorMessage != null,
              onDismiss: widget.viewModel.clearFeedback,
            ),
          Expanded(child: pages[_selectedIndex]),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) =>
            setState(() => _selectedIndex = index),
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'Usuários',
          ),
          NavigationDestination(
            icon: Icon(Icons.inbox_outlined),
            selectedIcon: Icon(Icons.inbox),
            label: 'Fila',
          ),
          NavigationDestination(
            icon: Icon(Icons.workspace_premium_outlined),
            selectedIcon: Icon(Icons.workspace_premium),
            label: 'Premium',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Configurações',
          ),
        ],
      ),
    );
  }
}

class _FeedbackBanner extends StatelessWidget {
  const _FeedbackBanner({
    required this.message,
    required this.isError,
    required this.onDismiss,
  });

  final String message;
  final bool isError;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: isError ? colors.errorContainer : colors.secondaryContainer,
      child: ListTile(
        title: Text(message),
        trailing: IconButton(
          tooltip: 'Fechar mensagem',
          onPressed: onDismiss,
          icon: const Icon(Icons.close),
        ),
      ),
    );
  }
}

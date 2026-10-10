import 'package:flutter/material.dart';

import 'admin_view_model.dart';
import 'editais_page.dart';
import 'login_page.dart';
import 'settings_page.dart';
import 'users_page.dart';

class AdminApp extends StatefulWidget {
  const AdminApp({super.key, required this.viewModel});

  final AdminViewModel viewModel;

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

class _AdminHome extends StatelessWidget {
  const _AdminHome({required this.viewModel});

  final AdminViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final state = viewModel.state;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Cronos Editais Administração'),
          actions: <Widget>[
            IconButton(
              tooltip: 'Sair',
              onPressed: viewModel.logout,
              icon: const Icon(Icons.logout),
            ),
          ],
          bottom: const TabBar(
            tabs: <Widget>[
              Tab(text: 'Usuários', icon: Icon(Icons.people_outline)),
              Tab(text: 'Configurações', icon: Icon(Icons.settings_outlined)),
              Tab(text: 'Editais', icon: Icon(Icons.article_outlined)),
            ],
          ),
        ),
        body: Column(
          children: <Widget>[
            if (state.errorMessage != null || state.noticeMessage != null)
              _FeedbackBanner(
                message: state.errorMessage ?? state.noticeMessage!,
                isError: state.errorMessage != null,
                onDismiss: viewModel.clearFeedback,
              ),
            Expanded(
              child: TabBarView(
                children: <Widget>[
                  UsersPage(viewModel: viewModel),
                  SettingsPage(viewModel: viewModel),
                  EditaisPage(viewModel: viewModel),
                ],
              ),
            ),
          ],
        ),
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

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'data/admin_repository_http.dart';
import 'data/admin_transport.dart';
import 'data/remembered_login_store.dart';
import 'data/session_store.dart';
import 'ui/admin_app.dart';
import 'ui/admin_view_model.dart';

const adminAppTitle = 'Cronos Editais Administração';
const adminAndroidPackage = 'com.cronoseditais.admin';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  final transport = AdminTransport(
    client: http.Client(),
    sessionStore: SessionStore(
      const FlutterSecureStorage(),
      legacyPreferences: preferences,
    ),
  );
  runApp(
    AdminMobileApp(
      viewModel: AdminViewModel(AdminRepositoryHttp(transport)),
      rememberedLoginStore: RememberedLoginStore(const FlutterSecureStorage()),
    ),
  );
}

class AdminMobileApp extends StatelessWidget {
  const AdminMobileApp({super.key, this.viewModel, this.rememberedLoginStore});

  final AdminViewModel? viewModel;
  final RememberedLoginStore? rememberedLoginStore;

  @override
  Widget build(BuildContext context) {
    if (viewModel != null) {
      return AdminApp(
        viewModel: viewModel!,
        rememberedLoginStore: rememberedLoginStore,
      );
    }
    return MaterialApp(
      title: adminAppTitle,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: Scaffold(
        appBar: AppBar(title: const Text(adminAppTitle)),
        body: const Center(child: Text('Carregando administração...')),
      ),
    );
  }
}

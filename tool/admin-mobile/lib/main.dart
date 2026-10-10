import 'package:flutter/material.dart';

const adminAppTitle = 'Cronos Editais Administração';
const adminAndroidPackage = 'com.cronoseditais.admin';

void main() {
  runApp(const AdminMobileApp());
}

class AdminMobileApp extends StatelessWidget {
  const AdminMobileApp({super.key});

  @override
  Widget build(BuildContext context) {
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
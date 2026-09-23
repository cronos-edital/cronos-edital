import 'dart:async';

import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'db/app_storage.dart';
import 'servicos/ad_service.dart';
import 'servicos/licenca_service.dart';
import 'servicos/premium_gate.dart';
import 'telas/tela_inicial.dart';
import 'telas/tela_licenca.dart';
import 'theme_controller.dart';
import 'widgets/banner_ad_host.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _inicializarAplicacao();
  unawaited(AdService.instance.initialize());
  runApp(const CronosEditalApp());
}

Future<void> _inicializarAplicacao() async {
  await AppStorage.getInstance();
  await ThemeController.instance.carregar();
  await PremiumGate.instance.initialize();
}

class CronosEditalApp extends StatelessWidget {
  const CronosEditalApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.instance.modeNotifier,
      builder: (context, themeMode, _) {
        return MaterialApp(
          title: AppBrand.name,
          debugShowCheckedModeBanner: false,
          themeMode: themeMode,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          builder: (context, child) =>
              BannerAdHost(child: child ?? const SizedBox.shrink()),
          home: const _PortaoDeLicenca(),
        );
      },
    );
  }
}

class _PortaoDeLicenca extends StatefulWidget {
  const _PortaoDeLicenca();

  @override
  State<_PortaoDeLicenca> createState() => _PortaoDeLicencaState();
}

class _PortaoDeLicencaState extends State<_PortaoDeLicenca> {
  late Future<bool> _licencaValida;

  @override
  void initState() {
    super.initState();
    _licencaValida = LicencaService.possuiLicencaValida();
  }

  void _liberarAcesso() {
    setState(() {
      _licencaValida = Future<bool>.value(true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _licencaValida,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.data == true) {
          return const TelaInicialMobile();
        }

        return TelaLicenca(aoLiberar: _liberarAcesso);
      },
    );
  }
}

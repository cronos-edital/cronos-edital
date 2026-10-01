import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tracker_editais/l10n/app_localizations.dart';

import 'app_theme.dart';
import 'db/app_storage.dart';
import 'servicos/ad_service.dart';
import 'servicos/legacy_license_cleanup.dart';
import 'servicos/offline_license.dart';
import 'servicos/premium_gate.dart';
import 'servicos/subscription_service.dart';
import 'telas/tela_inicial.dart';
import 'theme_controller.dart';
import 'widgets/banner_ad_host.dart';
import 'widgets/interstitial_ad_host.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _inicializarAplicacao();
  unawaited(SubscriptionService.instance.initialize());
  unawaited(AdService.instance.initialize());
  runApp(const CronosEditalApp());
}

Future<void> _inicializarAplicacao() async {
  await LegacyLicenseCleanup.run();
  await AppStorage.getInstance();
  await ThemeController.instance.carregar();
  await PremiumGate.instance.initialize();
  await OfflineLicenseService.instance.initialize();
}

class CronosEditalApp extends StatelessWidget {
  const CronosEditalApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.instance.modeNotifier,
      builder: (context, themeMode, _) {
        return MaterialApp(
          onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
          debugShowCheckedModeBanner: false,
          locale: const Locale('pt', 'BR'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          themeMode: themeMode,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          builder: (context, child) => InterstitialAdHost(
            child: BannerAdHost(child: child ?? const SizedBox.shrink()),
          ),
          home: const TelaInicialMobile(),
        );
      },
    );
  }
}

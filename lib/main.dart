import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:tracker_editais/l10n/app_localizations.dart';

import 'app_theme.dart';
import 'db/app_storage.dart';
import 'domain/models/sessao_foco.dart';
import 'servicos/ad_service.dart';
import 'servicos/android_focus_notification_gateway.dart';
import 'servicos/legacy_license_cleanup.dart';
import 'servicos/offline_license.dart';
import 'servicos/notificacoes_editais_service.dart';
import 'servicos/premium_gate.dart';
import 'servicos/premium_deep_link.dart';
import 'servicos/focus_notification_gateway.dart';
import 'servicos/sessao_foco_controller.dart';
import 'servicos/sessao_foco_repository.dart';
import 'servicos/subscription_service.dart';
import 'telas/tela_editais_premium.dart';
import 'telas/tela_inicial.dart';
import 'theme_controller.dart';
import 'widgets/banner_ad_host.dart';
import 'widgets/interstitial_ad_host.dart';
import 'widgets/sessao_foco_host.dart';

/// Instância do controller de sessão de foco. Antes de `main()` rodar (ex.:
/// `widget_test.dart`, que faz `pumpWidget(CronosEditalApp())` direto, sem
/// passar por `_inicializarAplicacao`), um fallback em memória evita
/// `LateInitializationError` sem precisar que os testes montem o app todo.
SessaoFocoController? _sessaoFocoControllerInstancia;

SessaoFocoController get _sessaoFocoController =>
    _sessaoFocoControllerInstancia ??= SessaoFocoController(
      repository: _SessaoFocoRepositoryEmMemoria(),
      historicoWriter: _SessaoHistoricoWriterNulo(),
      notificationGateway: const UnsupportedFocusNotificationGateway(),
    );

set _sessaoFocoController(SessaoFocoController controller) {
  _sessaoFocoControllerInstancia = controller;
}

class _SessaoFocoRepositoryEmMemoria implements SessaoFocoRepository {
  SessaoFoco? _sessao;

  @override
  Future<SessaoFoco?> ler() async => _sessao;

  @override
  Future<void> salvar(SessaoFoco sessao) async => _sessao = sessao;

  @override
  Future<void> remover() async => _sessao = null;
}

class _SessaoHistoricoWriterNulo implements SessaoHistoricoWriter {
  @override
  Future<void> registrar(SessaoFoco sessao) async {}
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _inicializarAplicacao();
  unawaited(SubscriptionService.instance.initialize());
  unawaited(AdService.instance.initialize());
  runApp(const CronosEditalApp());
}

Future<void> _inicializarAplicacao() async {
  await LegacyLicenseCleanup.run();
  final storage = await AppStorage.getInstance();
  _sessaoFocoController = SessaoFocoController(
    repository: AppStorageSessaoFocoRepository(storage),
    historicoWriter: AppStorageSessaoHistoricoWriter(storage),
    notificationGateway: createFocusNotificationGateway(),
  );
  await ThemeController.instance.carregar();
  await PremiumGate.instance.initialize();
  await OfflineLicenseService.instance.initialize();
  // Primeira sincronização depois da licença resolvida: sem Premium verificado
  // o serviço nem toca a rede, então um usuário Free não gasta uma requisição.
  await NotificacoesEditaisService.instance.carregar();
}

class CronosEditalApp extends StatefulWidget {
  const CronosEditalApp({super.key});

  @override
  State<CronosEditalApp> createState() => _CronosEditalAppState();
}

class _CronosEditalAppState extends State<CronosEditalApp>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  late final StreamSubscription<Uri> _deepLinkSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _deepLinkSubscription = AppLinks().uriLinkStream.listen(_abrirDeepLink);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Retomar o app é o momento de recuar a caixa: o usuário pode ter acabado
    // de receber uma entrega no painel. A sincronização nunca abre item por
    // conta própria — só atualiza a lista e o contador.
    if (state != AppLifecycleState.resumed) return;
    unawaited(NotificacoesEditaisService.instance.carregar());
  }

  void _abrirDeepLink(Uri uri) {
    final editalId = editalPremiumDoLink(uri);
    if (editalId == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _navigatorKey.currentState?.push(
        MaterialPageRoute<void>(
          builder: (_) => TelaEditaisPremium(buscaInicial: editalId),
        ),
      );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _deepLinkSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.instance.modeNotifier,
      builder: (context, themeMode, _) {
        return MaterialApp(
          navigatorKey: _navigatorKey,
          onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
          debugShowCheckedModeBanner: false,
          locale: const Locale('pt', 'BR'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          themeMode: themeMode,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          builder: (context, child) => SessaoFocoHost(
            controller: _sessaoFocoController,
            child: InterstitialAdHost(
              child: BannerAdHost(child: child ?? const SizedBox.shrink()),
            ),
          ),
          home: const TelaInicialMobile(),
        );
      },
    );
  }
}

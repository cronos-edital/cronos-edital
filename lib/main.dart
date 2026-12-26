import 'dart:async';

import 'package:flutter/material.dart';
import 'cronometro_screen.dart';
import 'package:cronos_edital/l10n/app_localizations.dart';

import 'app_theme.dart';
import 'db/app_storage.dart';
import 'desktop/casca_desktop.dart';
import 'desktop/layout_desktop.dart';
import 'domain/models/sessao_foco.dart';
import 'servicos/android_focus_notification_gateway.dart';
import 'servicos/focus_notification_gateway.dart';
import 'servicos/sessao_foco_controller.dart';
import 'servicos/sessao_foco_repository.dart';
import 'servicos/notificacoes/lembretes_service.dart';
import 'srs/srs_config.dart';
import 'telas/tela_inicial.dart';
import 'theme_controller.dart';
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
  runApp(const CronosEditalApp());
}

Future<void> _inicializarAplicacao() async {
  final storage = await AppStorage.getInstance();
  _sessaoFocoController = SessaoFocoController(
    repository: AppStorageSessaoFocoRepository(storage),
    historicoWriter: AppStorageSessaoHistoricoWriter(storage),
    notificationGateway: createFocusNotificationGateway(),
  );
  await ThemeController.instance.carregar();
  await SrsConfig.carregar(storage);
  _lembretesHabilitados = true;
  LembretesService.instancia.escutarAlteracoes();
  unawaited(LembretesService.instancia.reagendar());
}

/// Só o app real (via `main`) agenda lembretes; testes que montam o widget
/// direto não tocam no agendador da plataforma.
bool _lembretesHabilitados = false;

class CronosEditalApp extends StatefulWidget {
  const CronosEditalApp({super.key});

  @override
  State<CronosEditalApp> createState() => _CronosEditalAppState();
}

class _CronosEditalAppState extends State<CronosEditalApp>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Ao voltar para o app, recalcula os lembretes com os dados novos
    // (revisões feitas, sessão registrada hoje etc.).
    if (state == AppLifecycleState.resumed && _lembretesHabilitados) {
      unawaited(LembretesService.instancia.reagendar());
    }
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
            onContinuar: () => _navigatorKey.currentState?.push(
              MaterialPageRoute<void>(builder: (_) => const CronometroScreen()),
            ),
            child: child ?? const SizedBox.shrink(),
          ),
          home: usarLayoutDesktop()
              ? const CascaDesktop()
              : const TelaInicialMobile(),
        );
      },
    );
  }
}

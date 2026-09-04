import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'theme_controller.dart';
import 'db/app_storage.dart';
import 'telas/tela_inicial.dart';
import 'telas/tela_licenca.dart';
import 'servicos/licenca_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppStorage.getInstance();
  await ThemeController.instance.carregar();
  runApp(const MeuRastreadorApp());
}

class MeuRastreadorApp extends StatelessWidget {
  const MeuRastreadorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.instance.modeNotifier,
      builder: (context, modoAtual, _) {
        return MaterialApp(
          title: AppBrand.name,
          debugShowCheckedModeBanner: false,
          themeMode: modoAtual,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          // Antes de mostrar a tela inicial, confere se este dispositivo
          // já tem uma licença válida. Se não tiver, mostra a tela de
          // ativação; se tiver, pula direto pra tela inicial de sempre.
          home: const _PortaoDeLicenca(),
        );
      },
    );
  }
}

/// Decide, na abertura do app, entre mostrar a tela de ativação de licença
/// ou a tela inicial normal — sem mexer no resto da navegação do app.
class _PortaoDeLicenca extends StatefulWidget {
  const _PortaoDeLicenca();

  @override
  State<_PortaoDeLicenca> createState() => _PortaoDeLicencaState();
}

class _PortaoDeLicencaState extends State<_PortaoDeLicenca> {
  bool _verificando = true;
  bool _liberado = false;

  @override
  void initState() {
    super.initState();
    _verificar();
  }

  Future<void> _verificar() async {
    final liberado = await LicencaService.possuiLicencaValida();
    if (mounted) {
      setState(() {
        _liberado = liberado;
        _verificando = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_verificando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_liberado) {
      return const TelaInicialMobile();
    }
    return TelaLicenca(
      aoLiberar: () => setState(() => _liberado = true),
    );
  }
}
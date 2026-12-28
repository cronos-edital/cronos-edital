import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_theme.dart';
import '../cronometro_screen.dart';
import '../domain/models/sessao_foco.dart';
import '../sync/sync_service.dart';
import '../telas/tela_agenda.dart';
import '../telas/tela_banco_questoes.dart';
import '../telas/tela_inicial.dart';
import '../telas/tela_mais.dart';
import '../widgets/sessao_foco_host.dart';

/// Abas com navegacao propria. "Estudar" nao esta aqui: e uma acao que abre o
/// cronometro em tela cheia (ver [CascaMobile]).
enum _Aba { inicio, agenda, questoes, mais }

/// Casca do celular: barra de navegacao inferior com uma pilha de telas por
/// aba (trocar de aba nao perde a posicao) e o botao "Estudar" ao centro.
class CascaMobile extends StatefulWidget {
  const CascaMobile({super.key});

  @override
  State<CascaMobile> createState() => _CascaMobileState();
}

class _CascaMobileState extends State<CascaMobile> {
  // Destinos da barra: Inicio, Estudar (acao), Agenda, Questoes, Mais.
  static const _destinoEstudar = 1;
  static const _abaPorDestino = [
    _Aba.inicio,
    null,
    _Aba.agenda,
    _Aba.questoes,
    _Aba.mais,
  ];

  _Aba _atual = _Aba.inicio;
  final Set<_Aba> _visitadas = {_Aba.inicio};
  final Map<_Aba, GlobalKey<NavigatorState>> _navegadores = {
    for (final aba in _Aba.values) aba: GlobalKey<NavigatorState>(),
  };
  final ValueNotifier<int> _recarregarInicio = ValueNotifier(0);

  NavigatorState? get _navegadorAtual => _navegadores[_atual]!.currentState;

  @override
  void initState() {
    super.initState();
    SyncService.instancia.dadosRecebidos.addListener(_aoReceberDadosSync);
  }

  @override
  void dispose() {
    SyncService.instancia.dadosRecebidos.removeListener(_aoReceberDadosSync);
    _recarregarInicio.dispose();
    super.dispose();
  }

  /// Dados vindos de outro aparelho: a tela inicial relê o banco.
  void _aoReceberDadosSync() => _recarregarInicio.value++;

  Widget _construir(_Aba aba) => switch (aba) {
    _Aba.inicio => TelaInicialMobile(recarregar: _recarregarInicio),
    _Aba.agenda => const TelaAgenda(),
    _Aba.questoes => const TelaBancoQuestoes(),
    _Aba.mais => const TelaMais(),
  };

  void _selecionarDestino(int destino) {
    if (destino == _destinoEstudar) {
      _estudar();
      return;
    }
    final aba = _abaPorDestino[destino]!;
    if (aba == _atual) {
      // Tocar de novo na aba ativa volta ao inicio dela.
      _navegadorAtual?.popUntil((rota) => rota.isFirst);
      return;
    }
    setState(() {
      _atual = aba;
      _visitadas.add(aba);
    });
    if (aba == _Aba.inicio) _recarregarInicio.value++;
  }

  Future<void> _estudar() async {
    await Navigator.of(
      context,
      rootNavigator: true,
    ).push(MaterialPageRoute(builder: (_) => const CronometroScreen()));
    _recarregarInicio.value++;
  }

  Future<void> _aoVoltar(bool jaTratado, Object? _) async {
    if (jaTratado) return;
    final navegador = _navegadorAtual;
    if (navegador != null && await navegador.maybePop()) return;
    if (_atual != _Aba.inicio) {
      _selecionarDestino(0);
      return;
    }
    await SystemNavigator.pop();
  }

  int get _destinoSelecionado => _abaPorDestino.indexOf(_atual);

  @override
  Widget build(BuildContext context) {
    final cores = context.cores;
    final sessao = SessaoFocoHost.controllerOf(context).sessaoAtual;
    final pausada = sessao?.estado == EstadoSessaoFoco.pausada;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _aoVoltar,
      child: Scaffold(
        body: IndexedStack(
          index: _Aba.values.indexOf(_atual),
          children: [
            for (final aba in _Aba.values)
              if (_visitadas.contains(aba))
                Navigator(
                  key: _navegadores[aba],
                  onGenerateRoute: (_) =>
                      MaterialPageRoute(builder: (_) => _construir(aba)),
                )
              else
                const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: NavigationBarTheme(
          data: NavigationBarThemeData(
            indicatorColor: cores.destaque,
            iconTheme: WidgetStateProperty.resolveWith(
              (estados) => IconThemeData(
                color: estados.contains(WidgetState.selected)
                    ? cores.onDestaque
                    : null,
              ),
            ),
          ),
          child: NavigationBar(
            selectedIndex: _destinoSelecionado,
            onDestinationSelected: _selecionarDestino,
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.dashboard_outlined),
                selectedIcon: Icon(Icons.dashboard),
                label: 'Início',
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: sessao != null,
                  backgroundColor: pausada ? cores.alerta : cores.sucesso,
                  smallSize: 10,
                  child: const Icon(Icons.timer_outlined),
                ),
                label: sessao == null
                    ? 'Estudar'
                    : (pausada ? 'Pausado' : 'Estudando'),
                tooltip: 'Abrir o cronômetro de estudo',
              ),
              const NavigationDestination(
                icon: Icon(Icons.calendar_month_outlined),
                selectedIcon: Icon(Icons.calendar_month),
                label: 'Agenda',
              ),
              const NavigationDestination(
                icon: Icon(Icons.quiz_outlined),
                selectedIcon: Icon(Icons.quiz),
                label: 'Questões',
              ),
              const NavigationDestination(
                icon: Icon(Icons.more_horiz),
                label: 'Mais',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

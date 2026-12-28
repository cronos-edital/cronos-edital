import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_theme.dart';
import '../cronometro_screen.dart';
import '../domain/models/sessao_foco.dart';
import '../telas/tela_agenda.dart';
import '../telas/tela_banco_questoes.dart';
import '../telas/tela_biblioteca.dart';
import '../telas/tela_inicial.dart';
import '../telas/tela_materias_agrupadas.dart';
import '../telas/tela_preferencias_notificacoes.dart';
import '../sync/sync_service.dart';
import '../telas/tela_sincronizacao.dart';
import '../telas/tela_sobre.dart';
import '../widgets/sessao_foco_host.dart';

class _Secao {
  final String titulo;
  final IconData icone;
  final Widget Function(Listenable recarregar) construir;

  const _Secao(this.titulo, this.icone, this.construir);
}

final List<_Secao> _secoes = [
  _Secao(
    'Início',
    Icons.dashboard_outlined,
    (recarregar) => TelaInicialMobile(recarregar: recarregar),
  ),
  _Secao('Agenda', Icons.calendar_month_outlined, (_) => const TelaAgenda()),
  _Secao(
    'Matérias',
    Icons.school_outlined,
    (_) => const TelaMateriasAgrupadas(),
  ),
  _Secao('Questões', Icons.quiz_outlined, (_) => const TelaBancoQuestoes()),
  _Secao('Biblioteca', Icons.menu_book_outlined, (_) => const TelaBiblioteca()),
  _Secao(
    'Notificações',
    Icons.notifications_none,
    (_) => const TelaPreferenciasNotificacoes(),
  ),
  _Secao('Sincronização', Icons.sync, (_) => const TelaSincronizacao()),
  _Secao('Sobre', Icons.info_outline, (_) => const TelaSobre()),
];

const _teclasNumericas = [
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
  LogicalKeyboardKey.digit4,
  LogicalKeyboardKey.digit5,
  LogicalKeyboardKey.digit6,
  LogicalKeyboardKey.digit7,
];

/// Janela do computador: menu lateral fixo e uma área de trabalho em que cada
/// seção tem a própria navegação.
class CascaDesktop extends StatefulWidget {
  const CascaDesktop({super.key});

  @override
  State<CascaDesktop> createState() => _CascaDesktopState();
}

class _CascaDesktopState extends State<CascaDesktop> {
  int _atual = 0;

  // Seções visitadas continuam montadas: trocar de seção não pode derrubar um
  // cronômetro ou simulado em andamento.
  final Set<int> _visitadas = {0};
  final List<GlobalKey<NavigatorState>> _navegadores = List.generate(
    _secoes.length,
    (_) => GlobalKey<NavigatorState>(),
  );
  final ValueNotifier<int> _recarregarInicio = ValueNotifier(0);

  NavigatorState? get _navegadorAtual => _navegadores[_atual].currentState;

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

  void _selecionar(int indice) {
    if (indice == _atual) {
      _navegadorAtual?.maybePop();
      return;
    }
    setState(() {
      _atual = indice;
      _visitadas.add(indice);
    });
    if (indice == 0) _recarregarInicio.value++;
  }

  Future<void> _estudar() async {
    await _navegadorAtual?.push(
      MaterialPageRoute(builder: (_) => const CronometroScreen()),
    );
    _recarregarInicio.value++;
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        for (var i = 0; i < _teclasNumericas.length; i++)
          SingleActivator(_teclasNumericas[i], control: true): () =>
              _selecionar(i),
        const SingleActivator(LogicalKeyboardKey.keyE, control: true): _estudar,
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            _navegadorAtual?.maybePop(),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: Row(
            children: [
              _MenuLateral(
                atual: _atual,
                onSelecionar: _selecionar,
                onEstudar: _estudar,
              ),
              Expanded(
                child: IndexedStack(
                  index: _atual,
                  children: [
                    for (var i = 0; i < _secoes.length; i++)
                      if (_visitadas.contains(i))
                        Navigator(
                          key: _navegadores[i],
                          onGenerateRoute: (_) => MaterialPageRoute(
                            builder: (_) =>
                                _secoes[i].construir(_recarregarInicio),
                          ),
                        )
                      else
                        const SizedBox.shrink(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuLateral extends StatelessWidget {
  const _MenuLateral({
    required this.atual,
    required this.onSelecionar,
    required this.onEstudar,
  });

  final int atual;
  final ValueChanged<int> onSelecionar;
  final VoidCallback onEstudar;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppBrand.ink,
      child: SizedBox(
        width: 220,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 24, 20, 20),
              child: Text(
                AppBrand.name,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: [
                  for (var i = 0; i < _secoes.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Tooltip(
                        message: 'Ctrl+${i + 1}',
                        waitDuration: const Duration(milliseconds: 600),
                        child: ListTile(
                          dense: true,
                          selected: i == atual,
                          selectedTileColor: AppBrand.indigo,
                          selectedColor: Colors.white,
                          textColor: const Color(0xFFC5D0EE),
                          iconColor: const Color(0xFFC5D0EE),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          leading: Icon(_secoes[i].icone, size: 20),
                          title: Text(_secoes[i].titulo),
                          onTap: () => onSelecionar(i),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const _SessaoEmAndamento(),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Tooltip(
                message: 'Ctrl+E',
                child: FilledButton.icon(
                  onPressed: onEstudar,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppBrand.amber,
                    foregroundColor: AppBrand.onAmber,
                  ),
                  icon: const Icon(Icons.timer_outlined),
                  label: const Text('Estudar'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Matéria e situação da sessão de foco, sempre visíveis no menu.
class _SessaoEmAndamento extends StatelessWidget {
  const _SessaoEmAndamento();

  @override
  Widget build(BuildContext context) {
    final sessao = SessaoFocoHost.controllerOf(context).sessaoAtual;
    if (sessao == null) return const SizedBox.shrink();
    final pausada = sessao.estado == EstadoSessaoFoco.pausada;

    return ListTile(
      dense: true,
      textColor: Colors.white,
      iconColor: AppBrand.amber,
      leading: Icon(pausada ? Icons.pause_circle : Icons.play_circle),
      title: Text(
        sessao.materiaNome,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        pausada ? 'Sessão pausada' : 'Sessão em andamento',
        style: const TextStyle(color: Color(0xFFC5D0EE)),
      ),
    );
  }
}

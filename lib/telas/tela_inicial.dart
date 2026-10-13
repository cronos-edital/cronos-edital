import 'package:flutter/material.dart';
import 'package:tracker_editais/l10n/app_localizations.dart';

import '../db/app_storage.dart';
import '../domain/models/concurso_resumo.dart';
import '../servicos/premium_gate.dart';
import '../servicos/streak_service.dart';
import '../servicos/indicador_produtividade_service.dart';
import '../servicos/recordes_pessoais_service.dart';
import '../servicos/ranking_materias_service.dart';
import '../servicos/ciclo_estudos_service.dart';
import '../servicos/notificacoes_editais_service.dart';
import 'tela_edital.dart' as edital_tela;
import 'tela_cadastro_edital.dart' as cadastro_tela;
import 'tela_materias_agrupadas.dart';
import 'tela_biblioteca.dart';
import '../cronometro_screen.dart';
import '../theme_controller.dart';
import 'tela_editais_premium.dart';
import 'tela_notificacoes_editais.dart';
import '../controllers/tela_inicial_controller.dart';
import '../widgets/paywall_sheet.dart';
import '../widgets/tela_inicial/concurso_card.dart';
import '../widgets/tela_inicial/ciclo_estudos_card.dart';
import '../widgets/tela_inicial/destaques_card.dart';
import '../widgets/tela_inicial/estatisticas_gerais_card.dart';
import '../widgets/tela_inicial/indicador_produtividade_card.dart';
import '../widgets/tela_inicial/ranking_materias_card.dart';
import '../widgets/tela_inicial/selo_plano.dart';
import '../widgets/tela_inicial/streak_card.dart';
import '../widgets/tela_inicial/sugestao_card.dart';
import '../widgets/tela_inicial/streak_heatmap_sheet.dart';
import '../widgets/tela_inicial/sugestao_periodo_sheet.dart';
import '../widgets/tela_inicial/todos_simulados_sheet.dart';

class TelaInicialMobile extends StatefulWidget {
  const TelaInicialMobile({super.key});

  @override
  State<TelaInicialMobile> createState() => _TelaInicialMobileState();
}

class _TelaInicialMobileState extends State<TelaInicialMobile> {
  bool _carregando = true;
  List<ConcursoResumo> _concursos = [];
  int _totalConcursos = 0;
  int _totalSegundosGerais = 0;
  int _totalQuestoesGerais = 0;
  int _totalAcertosGerais = 0;
  StreakInfo? _streak;
  List<RecordePessoal> _destaques = [];
  SugestaoPreditiva? _sugestao;
  List<RankingMateria> _rankingMaterias = [];
  IndicadorProdutividade? _indicadorProdutividade;
  int _xpTotal = 0;
  List<BlocoCiclo> _cicloEstudos = [];
  int _minutosCicloEstudos = 120;

  @override
  void initState() {
    super.initState();
    _carregarDadosLocais();
  }

  Future<void> _carregarDadosLocais() async {
    setState(() => _carregando = true);
    final dados = await TelaInicialController.carregarDadosCompletos();

    if (!mounted) return;
    setState(() {
      _concursos = dados.concursos;
      _totalConcursos = dados.concursos.length;
      _totalSegundosGerais = dados.totalSegundosGerais;
      _totalQuestoesGerais = dados.totalQuestoesGerais;
      _totalAcertosGerais = dados.totalAcertosGerais;
      _streak = dados.streak;
      _destaques = dados.destaques;
      _sugestao = dados.sugestao;
      _rankingMaterias = dados.rankingMaterias;
      _indicadorProdutividade = dados.indicadorProdutividade;
      _xpTotal = dados.xpTotal;
      _cicloEstudos = dados.cicloEstudos;
      _minutosCicloEstudos = dados.minutosCicloEstudos;
      _carregando = false;
    });

    if (dados.streak != null) {
      if (dados.streak!.congelamentoUsadoAgora) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                '❄️ Você ficou um dia sem estudar, mas congelamos sua sequência automaticamente!',
              ),
              backgroundColor: Colors.blueAccent,
            ),
          );
        });
      }
      if (dados.streak!.marcoBatidoAgora != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '🏅 Marco de ${dados.streak!.marcoBatidoAgora} dias seguidos alcançado!',
              ),
              backgroundColor: Colors.amber.shade800,
            ),
          );
        });
      }
    }
  }

  Future<void> _abrirTodosSimulados() async {
    final dados = await TelaInicialController.carregarSimuladosAgrupados(
      _concursos,
    );
    if (!mounted) return;
    await TodosSimuladosSheet.show(context, dados: dados);
  }

  Future<void> _alternarContarEstatisticas(
    ConcursoResumo concurso,
    bool valor,
  ) async {
    await TelaInicialController.alterarContarEstatisticas(concurso.id, valor);
    await _carregarDadosLocais();
  }

  Future<void> _abrirEdital(
    BuildContext context,
    ConcursoResumo concurso,
  ) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            edital_tela.TelaEdital(concurso: concurso.concurso),
      ),
    );
    await _carregarDadosLocais();
  }

  Future<void> _abrirCronometro(
    BuildContext context, {
    String? materiaIdInicial,
  }) async {
    final resultado = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            CronometroScreen(materiaIdInicial: materiaIdInicial),
      ),
    );
    if (resultado == true) await _carregarDadosLocais();
  }

  Future<void> _editarConcurso(
    BuildContext context,
    ConcursoResumo concurso,
  ) async {
    final resultado = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => cadastro_tela.TelaCadastroEdital(
          concursoExistente: concurso.concurso.toJson(),
        ),
      ),
    );
    if (resultado == true) await _carregarDadosLocais();
  }

  Future<void> _confirmarEExcluirConcurso(
    BuildContext context,
    ConcursoResumo concurso,
  ) async {
    final nome = concurso.nome;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir edital?'),
        content: Text(
          'Isso vai apagar "$nome" e todas as matérias, tópicos, sessões de estudo e questões '
          'ligadas a ele neste dispositivo. Essa ação não pode ser desfeita.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;

    final storage = await AppStorage.getInstance();
    await storage.apagarConcursoCompleto(concurso.id);
    await _carregarDadosLocais();

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('"$nome" excluído deste dispositivo.')),
      );
    }
  }

  Future<void> _abrirSeletorDeTema(BuildContext context) async {
    final modoAtual = ThemeController.instance.modeNotifier.value;
    final escolhido = await showDialog<ThemeMode>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tema do app'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioGroup<ThemeMode>(
              groupValue: modoAtual,
              onChanged: (v) => Navigator.pop(context, v),
              child: Column(
                children: [
                  const RadioListTile<ThemeMode>(
                    title: Text('Automático (segue o sistema)'),
                    value: ThemeMode.system,
                  ),
                  const RadioListTile<ThemeMode>(
                    title: Text('Claro'),
                    value: ThemeMode.light,
                  ),
                  const RadioListTile<ThemeMode>(
                    title: Text('Escuro'),
                    value: ThemeMode.dark,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
    if (escolhido != null) await ThemeController.instance.definir(escolhido);
  }

  Future<void> _abrirCadastroEdital(BuildContext context) async {
    if (_carregando) return;

    if (!PremiumGate.instance.canAddEdital(_totalConcursos)) {
      await PaywallSheet.show(context);
      return;
    }

    final resultado = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => cadastro_tela.TelaCadastroEdital(),
      ),
    );
    if (resultado == true) await _carregarDadosLocais();
  }

  Future<void> _abrirMiniCalendarioStreak() async {
    final dados = await StreakService.obterHeatmapGlobal(semanas: 12);
    if (!mounted) return;
    await StreakHeatmapSheet.show(
      context,
      dados: dados,
      diasSeguidos: _streak?.diasSeguidos,
      recorde: _streak?.recorde,
      congelamentosDisponiveis: _streak?.congelamentosDisponiveis,
    );
  }

  Future<void> _abrirConfiguracaoPeriodoSugestao() async {
    final salvou = await SugestaoPeriodoSheet.show(context);
    if (salvou == true) await _carregarDadosLocais();
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final onSurface = tema.colorScheme.onSurface;

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        centerTitle: false,
        title: RichText(
          text: const TextSpan(
            children: [
              TextSpan(
                text: 'Cronos ',
                style: TextStyle(
                  color: Colors.blueAccent,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  fontStyle: FontStyle.italic,
                ),
              ),
              TextSpan(
                text: 'Edital',
                style: TextStyle(
                  color: Colors.lightBlue,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        actions: const [SeloPlano()],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrirCronometro(context),
        backgroundColor: const Color(0xFF27ae60),
        icon: const Icon(Icons.timer_outlined),
        label: const Text('Estudar'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _atalhosTopo(tema),
            _cabecalhoMural(onSurface),
            const SizedBox(height: 24),
            StreakCard(
              streak: _streak,
              onTap: _abrirMiniCalendarioStreak,
              xpTotal: _xpTotal,
            ),
            SugestaoCard(
              sugestao: _sugestao,
              onConfigurar: _abrirConfiguracaoPeriodoSugestao,
              onEstudar: (materiaId) =>
                  _abrirCronometro(context, materiaIdInicial: materiaId),
            ),
            DestaquesCard(destaques: _destaques),
            CicloEstudosCard(
              blocos: _cicloEstudos,
              minutosDisponiveisPorDia: _minutosCicloEstudos,
              onEstudar: (materiaId) =>
                  _abrirCronometro(context, materiaIdInicial: materiaId),
              onAjustarMinutos: (minutos) async {
                await TelaInicialController.atualizarMinutosCicloEstudos(
                  minutos,
                );
                await _carregarDadosLocais();
              },
            ),
            RankingMateriasCard(ranking: _rankingMaterias),
            _atalhoTodosSimulados(),
            EstatisticasGeraisCard(
              totalSegundos: _totalSegundosGerais,
              totalQuestoes: _totalQuestoesGerais,
              totalAcertos: _totalAcertosGerais,
              totalConcursos: _totalConcursos,
            ),
            IndicadorProdutividadeCard(indicador: _indicadorProdutividade),
            const SizedBox(height: 32),
            _cabecalhoConcursos(tema, onSurface),
            const SizedBox(height: 12),
            _contadorEditaisFree(tema),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _carregando
                    ? null
                    : () => _abrirCadastroEdital(context),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Cadastrar Novo Concurso'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.indigo,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            const SizedBox(height: 24),
            _listaConcursos(),
            _novoConcursoCard(tema, onSurface),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _contadorEditaisFree(ThemeData tema) {
    return ValueListenableBuilder<bool>(
      valueListenable: PremiumGate.instance.premiumNotifier,
      builder: (context, isPremium, _) {
        if (_carregando || isPremium) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            AppLocalizations.of(
              context,
            ).freeEditalUsage(_totalConcursos, PremiumGate.freeEditalLimit),
            style: tema.textTheme.bodySmall?.copyWith(color: Colors.grey),
          ),
        );
      },
    );
  }

  Widget _atalhosTopo(ThemeData tema) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: tema.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tema.dividerColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          IconButton(
            icon: const Icon(Icons.quiz_outlined, color: Colors.blueAccent),
            tooltip: 'Todos os simulados',
            onPressed: _abrirTodosSimulados,
          ),
          IconButton(
            icon: const Icon(Icons.school_outlined, color: Colors.indigo),
            tooltip: 'Matérias',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const TelaMateriasAgrupadas(),
              ),
            ).then((_) => _carregarDadosLocais()),
          ),
          IconButton(
            icon: const Icon(
              Icons.workspace_premium_outlined,
              color: Colors.amber,
            ),
            tooltip: 'Editais Premium',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const TelaEditaisPremium(),
              ),
            ).then((_) => _carregarDadosLocais()),
          ),
          ValueListenableBuilder<int>(
            valueListenable: NotificacoesEditaisService.instance.naoLidas,
            builder: (context, naoLidas, child) => IconButton(
              icon: Badge(
                isLabelVisible: naoLidas > 0,
                label: Text('$naoLidas'),
                child: const Icon(
                  Icons.notifications_none,
                  color: Colors.blueAccent,
                ),
              ),
              tooltip: 'Entregas de editais',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const TelaNotificacoesEditais(),
                ),
              ).then((_) => _carregarDadosLocais()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.menu_book_outlined, color: Colors.teal),
            tooltip: 'Minha Biblioteca',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const TelaBiblioteca()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.brightness_6_outlined),
            tooltip: 'Tema',
            onPressed: () => _abrirSeletorDeTema(context),
          ),
        ],
      ),
    );
  }

  Widget _cabecalhoMural(Color onSurface) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.blue.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Text(
            'MURAL DE CONCURSOS',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: Colors.blueAccent,
            ),
          ),
        ),
        const SizedBox(height: 12),
        RichText(
          text: TextSpan(
            children: [
              TextSpan(
                text: 'Meus ',
                style: TextStyle(
                  color: onSurface,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const TextSpan(
                text: 'Concursos',
                style: TextStyle(
                  color: Colors.deepPurpleAccent,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Cada concurso é uma batalha. Guarde cada reprovação, cada aprovação: essa é a história da sua jornada.',
          style: TextStyle(color: Colors.grey, fontSize: 13, height: 1.4),
        ),
      ],
    );
  }

  Widget _atalhoTodosSimulados() {
    return InkWell(
      onTap: _abrirTodosSimulados,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.purple.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.purple.withValues(alpha: 0.25)),
        ),
        child: const Row(
          children: [
            Icon(Icons.quiz_outlined, color: Colors.purple, size: 22),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Todos os simulados',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Agrupados por edital',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: Colors.grey),
          ],
        ),
      ),
    );
  }

  Widget _cabecalhoConcursos(ThemeData tema, Color onSurface) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Text(
                    'CONCURSOS EM FOCO TOTAL',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.blueAccent,
                      letterSpacing: 0.5,
                    ),
                  ),
                  SizedBox(width: 4),
                  Icon(Icons.track_changes, size: 12, color: Colors.redAccent),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Prioridade absoluta',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: onSurface,
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                'Concursos que estao no centro da sua rotina agora.',
                style: TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: tema.brightness == Brightness.dark
                ? Colors.white12
                : Colors.grey.shade200,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            '$_totalConcursos concursos',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: onSurface.withValues(alpha: 0.7),
            ),
          ),
        ),
      ],
    );
  }

  Widget _listaConcursos() {
    if (_carregando) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_concursos.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'Nenhum concurso encontrado.',
            style: TextStyle(color: Colors.grey),
          ),
        ),
      );
    }

    return Column(
      children: _concursos
          .map(
            (concurso) => ConcursoCard(
              concurso: concurso,
              onAlternarEstatisticas: (valor) =>
                  _alternarContarEstatisticas(concurso, valor),
              onEditar: () => _editarConcurso(context, concurso),
              onExcluir: () => _confirmarEExcluirConcurso(context, concurso),
              onAbrir: () => _abrirEdital(context, concurso),
            ),
          )
          .toList(),
    );
  }

  Widget _novoConcursoCard(ThemeData tema, Color onSurface) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: const BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
      child: OutlinedButton(
        onPressed: _carregando ? null : () => _abrirCadastroEdital(context),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 24),
          side: BorderSide(color: tema.dividerColor),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Column(
          children: [
            const Icon(Icons.add, color: Colors.grey),
            const SizedBox(height: 8),
            Text(
              'Novo concurso',
              style: TextStyle(fontWeight: FontWeight.bold, color: onSurface),
            ),
            const Text(
              'Importe JSON ou cadastre\nmanualmente',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}

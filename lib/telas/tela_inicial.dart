import '../app_theme.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/tela_inicial/cartao_hoje.dart';

import '../db/app_storage.dart';
import '../domain/models/concurso_resumo.dart';
import '../servicos/streak_service.dart';
import '../servicos/indicador_produtividade_service.dart';
import '../servicos/recordes_pessoais_service.dart';
import '../servicos/ranking_materias_service.dart';
import '../servicos/ciclo_estudos_service.dart';
import 'seletor_tema.dart';
import 'tela_preferencias_notificacoes.dart';
import 'tela_edital.dart' as edital_tela;
import 'tela_cadastro_edital.dart' as cadastro_tela;
import '../cronometro_screen.dart';
import '../controllers/tela_inicial_controller.dart';
import '../widgets/tela_inicial/concurso_card.dart';
import '../widgets/tela_inicial/ciclo_estudos_card.dart';
import '../widgets/tela_inicial/destaques_card.dart';
import '../widgets/tela_inicial/estatisticas_gerais_card.dart';
import '../widgets/tela_inicial/indicador_produtividade_card.dart';
import '../widgets/tela_inicial/ranking_materias_card.dart';
import '../widgets/tela_inicial/metas_card.dart';
import '../widgets/tela_inicial/streak_card.dart';
import '../widgets/tela_inicial/sugestao_card.dart';
import '../widgets/tela_inicial/streak_heatmap_sheet.dart';
import '../widgets/tela_inicial/sugestao_periodo_sheet.dart';
import '../widgets/tela_inicial/todos_simulados_sheet.dart';
import '../desktop/layout_desktop.dart';
import '../utils/tempo_utils.dart';

part 'tela_inicial_desktop.dart';

class TelaInicialMobile extends StatefulWidget {
  const TelaInicialMobile({super.key, this.recarregar});

  /// Avisa que os dados mudaram fora desta tela (menu lateral do computador).
  final Listenable? recarregar;

  @override
  State<TelaInicialMobile> createState() => _TelaInicialMobileState();
}

class _TelaInicialMobileState extends State<TelaInicialMobile> {
  bool _carregando = true;
  bool _desempenhoAberto = false;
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
  int _versaoDados = 0;
  List<BlocoCiclo> _cicloEstudos = [];
  int _minutosCicloEstudos = 120;

  @override
  void initState() {
    super.initState();
    widget.recarregar?.addListener(_carregarDadosLocais);
    _carregarDadosLocais();
    _lerDesempenhoAberto();
  }

  @override
  void dispose() {
    widget.recarregar?.removeListener(_carregarDadosLocais);
    super.dispose();
  }

  static const _chaveDesempenho = 'inicio_desempenho_aberto';

  Future<void> _lerDesempenhoAberto() async {
    final prefs = await SharedPreferences.getInstance();
    final aberto = prefs.getBool(_chaveDesempenho) ?? false;
    if (!mounted || aberto == _desempenhoAberto) return;
    setState(() => _desempenhoAberto = aberto);
  }

  Future<void> _salvarDesempenhoAberto(bool aberto) async {
    _desempenhoAberto = aberto;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_chaveDesempenho, aberto);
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
      _versaoDados++;
      _carregando = false;
    });

    if (dados.streak != null) {
      if (dados.streak!.congelamentoUsadoAgora) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '❄️ Você ficou um dia sem estudar, mas congelamos sua sequência automaticamente!',
              ),
              backgroundColor: context.cores.marca,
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
              backgroundColor: context.cores.destaque,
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
            style: TextButton.styleFrom(foregroundColor: context.cores.erro),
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

  Future<void> _abrirSeletorDeTema(BuildContext context) =>
      abrirSeletorDeTema(context);

  Future<void> _abrirCadastroEdital(BuildContext context) async {
    if (_carregando) return;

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
    if (usarLayoutDesktop()) return _construirDesktop(context);

    final tema = Theme.of(context);
    final onSurface = tema.colorScheme.onSurface;

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        centerTitle: false,
        title: RichText(
          text: TextSpan(
            children: [
              TextSpan(
                text: 'Cronos ',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  fontStyle: FontStyle.italic,
                ),
              ),
              TextSpan(
                text: 'Edital',
                style: TextStyle(
                  color: context.cores.destaque,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_none),
            tooltip: 'Notificações',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const TelaPreferenciasNotificacoes(),
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CartaoHoje(
              streak: _streak,
              sugestao: _sugestao,
              onEstudar: (materiaId) =>
                  _abrirCronometro(context, materiaIdInicial: materiaId),
              onAbrirStreak: _abrirMiniCalendarioStreak,
            ),
            MetasCard(versao: _versaoDados),
            _cabecalhoConcursos(tema, onSurface),
            const SizedBox(height: 12),
            _listaConcursos(),
            _novoConcursoCard(tema, onSurface),
            _atalhoTodosSimulados(),
            _secaoDesempenho(),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _secaoDesempenho() {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        key: ValueKey('desempenho-$_desempenhoAberto'),
        initiallyExpanded: _desempenhoAberto,
        onExpansionChanged: _salvarDesempenhoAberto,
        tilePadding: EdgeInsets.zero,
        title: const Text(
          'Desempenho',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        subtitle: const Text(
          'Ciclo, ranking, destaques e estatísticas',
          style: TextStyle(fontSize: 11),
        ),
        children: [
          DestaquesCard(destaques: _destaques),
          CicloEstudosCard(
            blocos: _cicloEstudos,
            minutosDisponiveisPorDia: _minutosCicloEstudos,
            onEstudar: (materiaId) =>
                _abrirCronometro(context, materiaIdInicial: materiaId),
            onAjustarMinutos: (minutos) async {
              await TelaInicialController.atualizarMinutosCicloEstudos(minutos);
              await _carregarDadosLocais();
            },
          ),
          RankingMateriasCard(ranking: _rankingMaterias),
          EstatisticasGeraisCard(
            totalSegundos: _totalSegundosGerais,
            totalQuestoes: _totalQuestoesGerais,
            totalAcertos: _totalAcertosGerais,
            totalConcursos: _totalConcursos,
          ),
          IndicadorProdutividadeCard(indicador: _indicadorProdutividade),
        ],
      ),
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
          color: context.cores.marca.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: context.cores.marca.withValues(alpha: 0.25),
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.quiz_outlined, color: context.cores.marca, size: 22),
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
              Row(
                children: [
                  Text(
                    'CONCURSOS EM FOCO TOTAL',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: context.cores.marca,
                      letterSpacing: 0.5,
                    ),
                  ),
                  SizedBox(width: 4),
                  Icon(
                    Icons.track_changes,
                    size: 12,
                    color: context.cores.erro,
                  ),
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
      return const _EsqueletoConcursos();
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

/// Placeholder de carregamento da lista de concursos (no lugar do spinner).
class _EsqueletoConcursos extends StatelessWidget {
  const _EsqueletoConcursos();

  @override
  Widget build(BuildContext context) {
    final cor = Theme.of(context).dividerColor.withValues(alpha: 0.5);
    return Semantics(
      label: 'Carregando concursos',
      child: Column(
        children: [
          for (var i = 0; i < 2; i++)
            Container(
              height: 96,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: cor,
                borderRadius: BorderRadius.circular(16),
              ),
            ),
        ],
      ),
    );
  }
}

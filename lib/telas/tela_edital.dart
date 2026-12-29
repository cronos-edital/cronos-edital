import '../app_theme.dart';
import 'package:flutter/material.dart';
import 'tela_materia.dart';
import '../cronometro_screen.dart';
import 'tela_flashcards.dart';
import 'tela_revisoes.dart';
import 'tela_historico.dart';
import 'tela_simulados.dart';
import 'tela_dashboard_simulados.dart';
import 'tela_cronograma.dart';
import '../domain/models/concurso.dart';
import '../domain/models/materia_resumo.dart';
import '../domain/models/questao.dart';
import '../domain/models/subtopico.dart';
import '../domain/models/topico.dart';
import '../servicos/vinculo_materias_service.dart';
import '../controllers/edital_controller.dart';
import '../utils/tempo_utils.dart';
import '../widgets/edital/configurar_data_dialog.dart';
import '../widgets/edital/edital_estatistica_card.dart';
import '../widgets/edital/materia_card.dart';
import '../widgets/edital/vincular_materia_sheet.dart';
import '../agenda/planejamento_reverso.dart';
import '../widgets/agenda/planejamento_reverso_card.dart';
import 'tela_agenda.dart';
import 'tela_caderno_erros.dart';
import 'tela_desempenho_banca.dart';
import '../desktop/layout_desktop.dart';

class TelaEdital extends StatefulWidget {
  final Concurso concurso;

  const TelaEdital({super.key, required this.concurso});

  @override
  State<TelaEdital> createState() => _TelaEditalState();
}

class _TelaEditalState extends State<TelaEdital> {
  bool _carregando = true;
  late Concurso _concurso;
  List<MateriaResumo> _materiasDesteConcurso = [];
  List<Topico> _todosTopicos = [];
  List<Subtopico> _todosSubtopicos = [];
  List<Questao> _todasQuestoes = [];

  int _totalSegundosConcurso = 0;
  int _totalResolvidasConcurso = 0;
  int _totalAcertosConcurso = 0;
  int _totalTopicosConcurso = 0;
  int _totalTopicosConcluidosConcurso = 0;
  int _segundosNaoAtribuidos = 0;

  @override
  void initState() {
    super.initState();
    _concurso = widget.concurso;
    _carregarEdital();
  }

  PlanejamentoReverso? _plano;

  /// Matéria aberta no painel da direita (computador).
  String? _materiaSelecionadaId;

  Future<void> _carregarEdital({bool silencioso = false}) async {
    if (!silencioso) setState(() => _carregando = true);

    final resultado = await EditalController.processarEdital(_concurso.id);
    final plano = await carregarPlanejamentoReverso(_concurso.toJson());

    if (!mounted) return;
    setState(() {
      _plano = plano;
      _materiasDesteConcurso = resultado.materiasDesteConcurso;
      _totalSegundosConcurso = resultado.totalSegundosConcurso;
      _totalResolvidasConcurso = resultado.totalResolvidasConcurso;
      _totalAcertosConcurso = resultado.totalAcertosConcurso;
      _totalTopicosConcurso = resultado.totalTopicosConcurso;
      _totalTopicosConcluidosConcurso =
          resultado.totalTopicosConcluidosConcurso;
      _segundosNaoAtribuidos = resultado.segundosNaoAtribuidos;
      _todosTopicos = resultado.todosTopicos;
      _todosSubtopicos = resultado.todosSubtopicos;
      _todasQuestoes = resultado.todasQuestoes;
      _carregando = false;
    });
  }

  String _calcularDiasProva() {
    final dataOriginal = _concurso.dataProva;
    if (dataOriginal == null) return 'Data não definida';

    var dataProva = dataOriginal;
    var hoje = DateTime.now();
    hoje = DateTime(hoje.year, hoje.month, hoje.day);
    dataProva = DateTime(dataProva.year, dataProva.month, dataProva.day);
    final diferenca = dataProva.difference(hoje).inDays;
    return diferenca < 0
        ? '0 dias para a prova'
        : '$diferenca dias para a prova';
  }

  Future<void> _alterarConfiguracoesData() async {
    final configuracao = await ConfigurarDataDialog.show(
      context,
      preEditalInicial: _concurso.preEdital == true,
      dataProvaInicial: _concurso.dataProva,
    );

    if (configuracao == null) return;

    final atualizado = await EditalController.atualizarConfiguracoesData(
      concurso: _concurso,
      preEdital: configuracao.preEdital,
      dataProva: configuracao.dataProva,
    );

    if (mounted && atualizado != null) {
      setState(() => _concurso = atualizado);
    }
  }

  Future<void> _abrirCronometro({String? materiaId, String? topicoId}) async {
    final resultado = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CronometroScreen(
          concursoIdInicial: _concurso.id,
          materiaIdInicial: materiaId,
          topicoIdInicial: topicoId,
        ),
      ),
    );
    if (resultado == true) await _carregarEdital();
  }

  TelaMateriaDetalhes _detalhesDaMateria(
    MateriaResumo materia, {
    Key? key,
    VoidCallback? onAlterado,
  }) {
    return TelaMateriaDetalhes(
      key: key,
      onAlterado: onAlterado,
      nomeMateria: materia.nome,
      concursoId: _concurso.id,
      materiaId: materia.id,
      topicos: _todosTopicos
          .where((topico) => topico.materiaId == materia.id)
          .map((topico) => topico.toJson())
          .toList(),
      subtopicos: _todosSubtopicos
          .map((subtopico) => subtopico.toJson())
          .toList(),
      questoes: _todasQuestoes.map((questao) => questao.toJson()).toList(),
      totalSegundos: materia.segundos,
      totalResolvidas: materia.resolvidas,
      totalAcertos: materia.acertos,
    );
  }

  Future<void> _abrirMateria(MateriaResumo materia) async {
    if (usarLayoutDesktop()) {
      setState(() => _materiaSelecionadaId = materia.id);
      return;
    }

    final resultado = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => _detalhesDaMateria(materia)),
    );
    if (resultado == true) await _carregarEdital();
  }

  /// Lista de matérias à esquerda e a matéria escolhida ao lado.
  Widget _doisPaineis(Widget lista) {
    final materia =
        _materiasDesteConcurso
            .where((m) => m.id == _materiaSelecionadaId)
            .firstOrNull ??
        _materiasDesteConcurso.firstOrNull;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: 420, child: lista),
        const VerticalDivider(width: 1),
        Expanded(
          child: materia == null
              ? const Center(child: Text('Nenhuma matéria para mostrar.'))
              : _detalhesDaMateria(
                  materia,
                  key: ValueKey(materia.id),
                  onAlterado: () => _carregarEdital(silencioso: true),
                ),
        ),
      ],
    );
  }

  Future<void> _abrirVincularMateria() async {
    final idConcurso = _concurso.id;
    final candidatas = await VinculoMateriasService.listarMateriasDisponiveis(
      idConcurso,
    );
    final jaVinculadas = await VinculoMateriasService.origensJaVinculadas(
      idConcurso,
    );

    if (!mounted) return;

    if (candidatas.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Nenhuma matéria encontrada em outros editais para vincular.',
          ),
        ),
      );
      return;
    }

    final escolhida = await VincularMateriaSheet.show(
      context,
      candidatas: candidatas,
      jaVinculadas: jaVinculadas,
    );

    if (escolhida == null || !mounted) return;

    final materiaOrigem = escolhida['materia'] as Map;
    final resultado = await VinculoMateriasService.vincularMateria(
      materiaOrigemId: materiaOrigem['id'].toString(),
      concursoDestinoId: idConcurso,
    );

    if (!mounted) return;

    if (resultado != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '"${resultado['nome']}" vinculada: tempo e progresso compartilhados.',
          ),
          backgroundColor: context.cores.sucesso,
        ),
      );
      await _carregarEdital();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível vincular essa matéria (pode já estar vinculada).',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final desktop = usarLayoutDesktop();
    final diasProva = _calcularDiasProva();
    final horasEstudadas = TempoUtils.formatarDuracao(_totalSegundosConcurso);
    final questoesResolvidas = _totalResolvidasConcurso.toString();
    final taxaAcertos = _totalResolvidasConcurso > 0
        ? '${((_totalAcertosConcurso / _totalResolvidasConcurso) * 100).toStringAsFixed(0)}%'
        : '—';
    final topicosConcluidosStr =
        '$_totalTopicosConcluidosConcurso/$_totalTopicosConcurso';

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _concurso.nome,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              overflow: TextOverflow.ellipsis,
            ),
            GestureDetector(
              onTap: _alterarConfiguracoesData,
              child: Row(
                children: [
                  Text(
                    diasProva,
                    style: TextStyle(
                      fontSize: 12,
                      color: context.cores.marca,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.edit, size: 12, color: context.cores.marca),
                ],
              ),
            ),
          ],
        ),
        elevation: 0,
        actions: [
          if (desktop)
            TextButton.icon(
              onPressed: () => _abrirCronometro(),
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Estudar agora'),
            ),
          IconButton(
            icon: const Icon(Icons.bar_chart_outlined),
            tooltip: 'Histórico',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) =>
                    TelaHistorico(concurso: _concurso.toJson()),
              ),
            ),
          ),
          _menuFerramentas(),
        ],
      ),
      floatingActionButton: desktop
          ? null
          : FloatingActionButton.extended(
              heroTag: null,
              onPressed: () => _abrirCronometro(),
              backgroundColor: context.cores.sucesso,
              icon: const Icon(Icons.play_arrow),
              label: const Text('Estudar agora'),
            ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : _comPaineis(
              desktop,
              RefreshIndicator(
                onRefresh: _carregarEdital,
                child: CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(
                      child: _gradeEstatisticas(
                        horasEstudadas: horasEstudadas,
                        questoesResolvidas: questoesResolvidas,
                        taxaAcertos: taxaAcertos,
                        topicosConcluidos: topicosConcluidosStr,
                      ),
                    ),
                    if (_plano != null)
                      SliverToBoxAdapter(
                        child: PlanejamentoReversoCard(plano: _plano!),
                      ),
                    if (_segundosNaoAtribuidos > 0)
                      SliverToBoxAdapter(child: _avisoTempoNaoAtribuido()),
                    SliverToBoxAdapter(child: _cabecalhoMaterias()),
                    if (_materiasDesteConcurso.isEmpty)
                      SliverToBoxAdapter(child: _estadoVazioMaterias())
                    else
                      SliverList(
                        delegate: SliverChildBuilderDelegate((context, index) {
                          final materia = _materiasDesteConcurso[index];
                          return MateriaCard(
                            materia: materia,
                            onAbrir: () => _abrirMateria(materia),
                            onEstudar: () =>
                                _abrirCronometro(materiaId: materia.id),
                          );
                        }, childCount: _materiasDesteConcurso.length),
                      ),
                    const SliverToBoxAdapter(child: SizedBox(height: 32)),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _comPaineis(bool desktop, Widget lista) =>
      desktop ? _doisPaineis(lista) : lista;

  Widget _menuFerramentas() {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert),
      tooltip: 'Mais Ferramentas',
      onSelected: (value) {
        Widget? destino;
        if (value == 'cronograma') {
          destino = TelaCronograma(concurso: _concurso.toJson());
        } else if (value == 'simulados') {
          destino = TelaSimulados(concurso: _concurso);
        } else if (value == 'progresso') {
          destino = TelaDashboardSimulados(concurso: _concurso.toJson());
        } else if (value == 'revisoes') {
          destino = TelaRevisoes(concurso: _concurso.toJson());
        } else if (value == 'flashcards') {
          destino = TelaFlashcardsMobile(concurso: _concurso.toJson());
        } else if (value == 'eventos') {
          abrirEventosDoConcurso(context, _concurso.toJson());
        } else if (value == 'agenda') {
          destino = const TelaAgenda();
        } else if (value == 'desempenho') {
          destino = TelaDesempenhoBanca(
            concursoId: _concurso.id,
            nomeConcurso: _concurso.nome,
          );
        } else if (value == 'erros') {
          destino = TelaCadernoErros(
            concursoId: _concurso.id,
            nomeConcurso: _concurso.nome,
          );
        }
        if (destino != null) {
          Navigator.push(context, MaterialPageRoute(builder: (_) => destino!));
        }
      },
      itemBuilder: (_) => const [
        PopupMenuItem<String>(
          value: 'cronograma',
          child: ListTile(
            leading: Icon(Icons.calendar_today_outlined),
            title: Text('Cronograma Inteligente'),
            contentPadding: EdgeInsets.zero,
            dense: true,
          ),
        ),
        PopupMenuItem<String>(
          value: 'simulados',
          child: ListTile(
            leading: Icon(Icons.assignment_outlined),
            title: Text('Simulados'),
            contentPadding: EdgeInsets.zero,
            dense: true,
          ),
        ),
        PopupMenuItem<String>(
          value: 'progresso',
          child: ListTile(
            leading: Icon(Icons.trending_up_outlined),
            title: Text('Progresso Simulados'),
            contentPadding: EdgeInsets.zero,
            dense: true,
          ),
        ),
        PopupMenuItem<String>(
          value: 'revisoes',
          child: ListTile(
            leading: Icon(Icons.refresh_outlined),
            title: Text('Revisões'),
            contentPadding: EdgeInsets.zero,
            dense: true,
          ),
        ),
        PopupMenuItem<String>(
          value: 'flashcards',
          child: ListTile(
            leading: Icon(Icons.style_outlined),
            title: Text('Flashcards'),
            contentPadding: EdgeInsets.zero,
            dense: true,
          ),
        ),
        PopupMenuItem<String>(
          value: 'eventos',
          child: ListTile(
            leading: Icon(Icons.event_note_outlined),
            title: Text('Eventos e prazos'),
            contentPadding: EdgeInsets.zero,
            dense: true,
          ),
        ),
        PopupMenuItem<String>(
          value: 'desempenho',
          child: ListTile(
            leading: Icon(Icons.insights_outlined),
            title: Text('Desempenho por banca'),
            contentPadding: EdgeInsets.zero,
            dense: true,
          ),
        ),
        PopupMenuItem<String>(
          value: 'erros',
          child: ListTile(
            leading: Icon(Icons.error_outline),
            title: Text('Caderno de erros'),
            contentPadding: EdgeInsets.zero,
            dense: true,
          ),
        ),
        PopupMenuItem<String>(
          value: 'agenda',
          child: ListTile(
            leading: Icon(Icons.calendar_month_outlined),
            title: Text('Agenda'),
            contentPadding: EdgeInsets.zero,
            dense: true,
          ),
        ),
      ],
    );
  }

  Widget _gradeEstatisticas({
    required String horasEstudadas,
    required String questoesResolvidas,
    required String taxaAcertos,
    required String topicosConcluidos,
  }) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: EditalEstatisticaCard(
                  valor: horasEstudadas,
                  subtitulo: '',
                  titulo: 'HORAS ESTUDADAS',
                  icone: Icons.timer_outlined,
                  corIcone: context.cores.marca,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: EditalEstatisticaCard(
                  valor: questoesResolvidas,
                  subtitulo: '',
                  titulo: 'QUESTÕES RESOLVIDAS',
                  icone: Icons.checklist,
                  corIcone: context.cores.marca,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: EditalEstatisticaCard(
                  valor: taxaAcertos,
                  subtitulo: '',
                  titulo: 'TAXA DE ACERTOS',
                  icone: Icons.track_changes,
                  corIcone: context.cores.erro,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: EditalEstatisticaCard(
                  valor: topicosConcluidos,
                  subtitulo: '',
                  titulo: 'TÓPICOS CONCLUÍDOS',
                  icone: Icons.check_box_outlined,
                  corIcone: context.cores.sucesso,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _avisoTempoNaoAtribuido() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: context.cores.alerta.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: context.cores.alerta.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 16, color: context.cores.alerta),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${TempoUtils.formatarDuracao(_segundosNaoAtribuidos)} contabilizados no total, mas sem matéria identificada. Sincronize novamente para corrigir a atribuição.',
              style: const TextStyle(fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cabecalhoMaterias() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Matérias',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                Text(
                  usarLayoutDesktop()
                      ? 'Clique para ver os tópicos'
                      : 'Toque para ver os tópicos',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.link, size: 20),
                tooltip: 'Vincular matéria de outro edital',
                onPressed: _abrirVincularMateria,
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? Colors.white12
                      : Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${_materiasDesteConcurso.length} matérias',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _estadoVazioMaterias() {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        children: [
          const Text(
            'Nenhuma matéria encontrada. Sincronize com o PC para importar o edital.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: _abrirVincularMateria,
            icon: const Icon(Icons.link, size: 16),
            label: const Text('Ou vincule uma matéria de outro edital'),
          ),
        ],
      ),
    );
  }
}

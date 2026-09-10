import 'package:flutter/material.dart';
import 'tela_materia.dart';
import '../cronometro_screen.dart';
import 'tela_flashcards.dart';
import 'tela_revisoes.dart';
import 'tela_historico.dart';
import 'tela_simulados.dart';
import 'tela_dashboard_simulados.dart';
import 'tela_cronograma.dart';
import '../servicos/vinculo_materias_service.dart';
import '../controllers/edital_controller.dart';
import '../utils/tempo_utils.dart';
import '../log_utils.dart';
import '../widgets/edital/configurar_data_dialog.dart';
import '../widgets/edital/edital_estatistica_card.dart';
import '../widgets/edital/materia_card.dart';
import '../widgets/edital/vincular_materia_sheet.dart';

class TelaEdital extends StatefulWidget {
  final Map<String, dynamic> concurso;

  const TelaEdital({super.key, required this.concurso});

  @override
  State<TelaEdital> createState() => _TelaEditalState();
}

class _TelaEditalState extends State<TelaEdital> {
  bool _carregando = true;
  List<Map<String, dynamic>> _materiasDesteConcurso = [];
  List<dynamic> _todosTopicos = [];
  List<dynamic> _todosSubtopicos = [];
  final List<dynamic> _todasSessoes = [];
  List<dynamic> _todasQuestoes = [];

  int _totalSegundosConcurso = 0;
  int _totalResolvidasConcurso = 0;
  int _totalAcertosConcurso = 0;
  int _totalTopicosConcurso = 0;
  int _totalTopicosConcluidosConcurso = 0;
  int _segundosNaoAtribuidos = 0;

  @override
  void initState() {
    super.initState();
    _carregarEdital();
  }

  Future<void> _carregarEdital() async {
    setState(() => _carregando = true);

    final resultado = await EditalController.processarEdital(
      widget.concurso['id'].toString(),
    );

    if (!mounted) return;
    setState(() {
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
    final dataProvaString =
        widget.concurso['data_prova'] ?? widget.concurso['dataProva'] ?? '';
    if (dataProvaString.toString().isEmpty) return 'Data não definida';

    try {
      var dataProva = DateTime.parse(dataProvaString.toString());
      var hoje = DateTime.now();
      hoje = DateTime(hoje.year, hoje.month, hoje.day);
      dataProva = DateTime(dataProva.year, dataProva.month, dataProva.day);
      final diferenca = dataProva.difference(hoje).inDays;
      return diferenca < 0
          ? '0 dias para a prova'
          : '$diferenca dias para a prova';
    } catch (e) {
      logErroTratado('TelaEdital._calcularDiasProva', e);
      return 'Data não definida';
    }
  }

  Future<void> _alterarConfiguracoesData() async {
    final dataAtualStr =
        widget.concurso['data_prova'] ?? widget.concurso['dataProva'] ?? '';
    final configuracao = await ConfigurarDataDialog.show(
      context,
      preEditalInicial: widget.concurso['preEdital'] == true,
      dataProvaInicial: dataAtualStr.toString().isEmpty
          ? null
          : DateTime.tryParse(dataAtualStr.toString()),
    );

    if (configuracao == null) return;

    await EditalController.atualizarConfiguracoesData(
      concurso: widget.concurso,
      preEdital: configuracao.preEdital,
      dataProva: configuracao.dataProva,
    );

    if (mounted) setState(() {});
  }

  Future<void> _abrirCronometro({String? materiaId, String? topicoId}) async {
    final resultado = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CronometroScreen(
          concursoIdInicial: widget.concurso['id'].toString(),
          materiaIdInicial: materiaId,
          topicoIdInicial: topicoId,
        ),
      ),
    );
    if (resultado == true) await _carregarEdital();
  }

  Future<void> _abrirMateria(Map<String, dynamic> materia) async {
    final materiaId = materia['id'].toString();
    final topicosDaMateria = _todosTopicos
        .whereType<Map>()
        .where((t) => (t['materiaId'] ?? '').toString() == materiaId)
        .map((t) => Map<String, dynamic>.from(t))
        .toList();

    final resultado = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TelaMateriaDetalhes(
          nomeMateria: materia['nome'] ?? materia['titulo'] ?? 'Matéria',
          concursoId: widget.concurso['id'].toString(),
          materiaId: materiaId,
          topicos: topicosDaMateria,
          subtopicos: _todosSubtopicos,
          questoes: _todasQuestoes,
          totalSegundos: materia['_segundos'] ?? 0,
          totalResolvidas: materia['_resolvidas'] ?? 0,
          totalAcertos: materia['_acertos'] ?? 0,
        ),
      ),
    );
    if (resultado == true) await _carregarEdital();
  }

  Future<void> _abrirVincularMateria() async {
    final idConcurso = widget.concurso['id'].toString();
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
          content: Text('"${resultado['nome']}" vinculada a este edital.'),
          backgroundColor: Colors.green,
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
    final titulo =
        widget.concurso['titulo'] ?? widget.concurso['nome'] ?? 'Edital';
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
              titulo.toString(),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              overflow: TextOverflow.ellipsis,
            ),
            GestureDetector(
              onTap: _alterarConfiguracoesData,
              child: Row(
                children: [
                  Text(
                    diasProva,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.blueAccent,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.edit, size: 12, color: Colors.blueAccent),
                ],
              ),
            ),
          ],
        ),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.bar_chart_outlined),
            tooltip: 'Histórico',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => TelaHistorico(concurso: widget.concurso),
              ),
            ),
          ),
          _menuFerramentas(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrirCronometro(),
        backgroundColor: const Color(0xFF27ae60),
        icon: const Icon(Icons.play_arrow),
        label: const Text('Estudar agora'),
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _carregarEdital,
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(child: _gradeEstatisticas(
                    horasEstudadas: horasEstudadas,
                    questoesResolvidas: questoesResolvidas,
                    taxaAcertos: taxaAcertos,
                    topicosConcluidos: topicosConcluidosStr,
                  )),
                  if (_segundosNaoAtribuidos > 0)
                    SliverToBoxAdapter(child: _avisoTempoNaoAtribuido()),
                  SliverToBoxAdapter(child: _cabecalhoMaterias()),
                  if (_materiasDesteConcurso.isEmpty)
                    SliverToBoxAdapter(child: _estadoVazioMaterias())
                  else
                    SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final materia = _materiasDesteConcurso[index];
                          return MateriaCard(
                            materia: materia,
                            onAbrir: () => _abrirMateria(materia),
                            onEstudar: () => _abrirCronometro(
                              materiaId: materia['id'].toString(),
                            ),
                          );
                        },
                        childCount: _materiasDesteConcurso.length,
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 32)),
                ],
              ),
            ),
    );
  }

  Widget _menuFerramentas() {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert),
      tooltip: 'Mais Ferramentas',
      onSelected: (value) {
        Widget? destino;
        if (value == 'cronograma') {
          destino = TelaCronograma(concurso: widget.concurso);
        } else if (value == 'simulados') {
          destino = TelaSimulados(concurso: widget.concurso);
        } else if (value == 'progresso') {
          destino = TelaDashboardSimulados(concurso: widget.concurso);
        } else if (value == 'revisoes') {
          destino = TelaRevisoes(concurso: widget.concurso);
        } else if (value == 'flashcards') {
          destino = TelaFlashcardsMobile(concurso: widget.concurso);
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
                  corIcone: Colors.blue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: EditalEstatisticaCard(
                  valor: questoesResolvidas,
                  subtitulo: '',
                  titulo: 'QUESTÕES RESOLVIDAS',
                  icone: Icons.checklist,
                  corIcone: Colors.deepPurpleAccent,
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
                  corIcone: Colors.redAccent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: EditalEstatisticaCard(
                  valor: topicosConcluidos,
                  subtitulo: '',
                  titulo: 'TÓPICOS CONCLUÍDOS',
                  icone: Icons.check_box_outlined,
                  corIcone: Colors.green,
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
        color: Colors.orange.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline, size: 16, color: Colors.orange),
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
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Matérias', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              Text('Toque para ver os tópicos', style: TextStyle(fontSize: 12, color: Colors.grey)),
            ],
          ),
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.link, size: 20),
                tooltip: 'Vincular matéria de outro edital',
                onPressed: _abrirVincularMateria,
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? Colors.white12
                      : Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${_materiasDesteConcurso.length} matérias',
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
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

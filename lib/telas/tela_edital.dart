import 'dart:convert';
import 'package:flutter/material.dart';
import '../db/app_storage.dart';
import '../db/database_helper.dart';
import 'tela_materia.dart';
import '../cronometro_screen.dart';
import 'tela_flashcards.dart';
import 'tela_revisoes.dart';
import 'tela_historico.dart';
import 'tela_simulados.dart';
import 'tela_dashboard_simulados.dart';
import 'tela_cronograma.dart';
import '../servicos/vinculo_materias_service.dart';

class TelaEdital extends StatefulWidget {
  final Map<String, dynamic> concurso;

  const TelaEdital({super.key, required this.concurso});

  @override
  _TelaEditalState createState() => _TelaEditalState();
}

class _TelaEditalState extends State<TelaEdital> {
  bool _carregando = true;
  List<Map<String, dynamic>> _materiasDesteConcurso = [];
  List<dynamic> _todosTopicos = [];
  List<dynamic> _todosSubtopicos = [];
  List<dynamic> _todasSessoes = [];
  List<dynamic> _todasQuestoes = [];

  // Estatísticas agregadas do concurso inteiro (topo da tela)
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

  Future<List<dynamic>> _lerLista(AppStorage prefs, String chave) async {
    final json = prefs.getString(chave);
    if (json == null || json.isEmpty) return [];
    try {
      final decoded = jsonDecode(json);
      return decoded is List ? decoded : [];
    } catch (_) {
      return [];
    }
  }

  String _idConcursoDaMateria(Map materia) {
    return (materia['concursoId'] ??
            materia['concurso_id'] ??
            materia['id_concurso'] ??
            '')
        .toString();
  }

  Future<void> _carregarEdital() async {
    setState(() => _carregando = true);
    final prefs = await AppStorage.getInstance();

    final todasMaterias = await DatabaseHelper.instance.getMateriasPorConcurso(
      widget.concurso['id'].toString(),
    );
    _todosTopicos = await _lerLista(prefs, 'ct_topicos');
    _todosSubtopicos = await _lerLista(prefs, 'ct_subtopicos');
    _todasSessoes = await _lerLista(prefs, 'ct_sessoes');
    _todasQuestoes = await _lerLista(prefs, 'ct_questoes');

    final idConcurso = widget.concurso['id'].toString();

    final materiasDoConcurso = todasMaterias
        .whereType<Map>()
        .where((m) => _idConcursoDaMateria(m) == idConcurso)
        .map((m) => Map<String, dynamic>.from(m))
        .toList();

    materiasDoConcurso.sort((a, b) {
      int ordemA = int.tryParse(a['ordem']?.toString() ?? '0') ?? 0;
      int ordemB = int.tryParse(b['ordem']?.toString() ?? '0') ?? 0;
      return ordemA.compareTo(ordemB);
    });

    _totalSegundosConcurso = 0;
    _totalResolvidasConcurso = 0;
    _totalAcertosConcurso = 0;
    _totalTopicosConcurso = 0;
    _totalTopicosConcluidosConcurso = 0;

    String normalizar(String s) => s.trim().toLowerCase();

    final sessoesDoConcursoAindaNaoAtribuidas = _todasSessoes
        .whereType<Map>()
        .where((s) => (s['concursoId'] ?? '').toString() == idConcurso)
        .toList();
    final questoesDoConcursoAindaNaoAtribuidas = _todasQuestoes
        .whereType<Map>()
        .where((q) => (q['concursoId'] ?? '').toString() == idConcurso)
        .toList();

    for (final materia in materiasDoConcurso) {
      final materiaId = materia['id'].toString();
      final nomeMateria = normalizar(
        (materia['nome'] ?? materia['titulo'] ?? '').toString(),
      );

      final topicosDaMateria = _todosTopicos
          .whereType<Map>()
          .where((t) => (t['materiaId'] ?? '').toString() == materiaId)
          .toList();

      bool sessaoDestaMateria(Map s) {
        if ((s['materiaId'] ?? '').toString() == materiaId) return true;
        final nomeSessao = s['materiaNome'];
        return nomeSessao != null &&
            nomeMateria.isNotEmpty &&
            normalizar(nomeSessao.toString()) == nomeMateria;
      }

      bool questaoDestaMateria(Map q) {
        if ((q['materiaId'] ?? '').toString() == materiaId) return true;
        final nomeQuestao = q['materiaNome'];
        return nomeQuestao != null &&
            nomeMateria.isNotEmpty &&
            normalizar(nomeQuestao.toString()) == nomeMateria;
      }

      final sessoesDaMateria = sessoesDoConcursoAindaNaoAtribuidas
          .where(sessaoDestaMateria)
          .toList();
      final segundos = sessoesDaMateria.fold<int>(
        0,
        (acc, s) =>
            acc + (int.tryParse(s['duracaoSegundos']?.toString() ?? '0') ?? 0),
      );
      sessoesDoConcursoAindaNaoAtribuidas.removeWhere(sessaoDestaMateria);

      final questoesDaMateria = questoesDoConcursoAindaNaoAtribuidas
          .where(questaoDestaMateria)
          .toList();
      int resolvidas = 0;
      int acertos = 0;
      for (final q in questoesDaMateria) {
        resolvidas += int.tryParse(q['resolvidas']?.toString() ?? '0') ?? 0;
        acertos += int.tryParse(q['acertos']?.toString() ?? '0') ?? 0;
      }
      questoesDoConcursoAindaNaoAtribuidas.removeWhere(questaoDestaMateria);

      final topicosConcluidos = topicosDaMateria
          .where((t) => t['estudado'] == true)
          .length;

      materia['_segundos'] = segundos;
      materia['_resolvidas'] = resolvidas;
      materia['_acertos'] = acertos;
      materia['_topicosTotal'] = topicosDaMateria.length;
      materia['_topicosConcluidos'] = topicosConcluidos;

      _totalSegundosConcurso += segundos;
      _totalResolvidasConcurso += resolvidas;
      _totalAcertosConcurso += acertos;
      _totalTopicosConcurso += topicosDaMateria.length;
      _totalTopicosConcluidosConcurso += topicosConcluidos;
    }

    _segundosNaoAtribuidos = sessoesDoConcursoAindaNaoAtribuidas.fold<int>(
      0,
      (acc, s) =>
          acc + (int.tryParse(s['duracaoSegundos']?.toString() ?? '0') ?? 0),
    );
    _totalSegundosConcurso += _segundosNaoAtribuidos;
    for (final q in questoesDoConcursoAindaNaoAtribuidas) {
      _totalResolvidasConcurso +=
          int.tryParse(q['resolvidas']?.toString() ?? '0') ?? 0;
      _totalAcertosConcurso +=
          int.tryParse(q['acertos']?.toString() ?? '0') ?? 0;
    }

    setState(() {
      _materiasDesteConcurso = materiasDoConcurso;
      _carregando = false;
    });
  }

  String _formatarTempo(int segundos) {
    if (segundos <= 0) return '0min';
    int minutos = segundos ~/ 60;
    if (minutos < 60) return '${minutos}min';
    int h = minutos ~/ 60;
    int m = minutos % 60;
    return m == 0 ? '${h}h' : '${h}h${m}min';
  }

  String _calcularDiasProva() {
    String dataProvaString =
        widget.concurso['data_prova'] ?? widget.concurso['dataProva'] ?? '';
    if (dataProvaString.isNotEmpty) {
      try {
        DateTime dataProva = DateTime.parse(dataProvaString);
        DateTime hoje = DateTime.now();
        hoje = DateTime(hoje.year, hoje.month, hoje.day);
        dataProva = DateTime(dataProva.year, dataProva.month, dataProva.day);
        int diferenca = dataProva.difference(hoje).inDays;
        return diferenca < 0
            ? '0 dias para a prova'
            : '$diferenca dias para a prova';
      } catch (e) {
        return 'Data não definida';
      }
    }
    return 'Data não definida';
  }

  // ── Diálogo para configurar Data da Prova / Pré-Edital ──
  Future<void> _alterarConfiguracoesData() async {
    bool isPreEdital = widget.concurso['preEdital'] == true;
    DateTime? dataSelecionada;

    String dataAtualStr =
        widget.concurso['data_prova'] ?? widget.concurso['dataProva'] ?? '';
    if (dataAtualStr.isNotEmpty) {
      dataSelecionada = DateTime.tryParse(dataAtualStr);
    }

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              title: const Text('Configurar Data da Prova'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    title: const Text('Modo Pré-Edital'),
                    subtitle: const Text('Sem data de prova definida'),
                    value: isPreEdital,
                    onChanged: (val) {
                      setStateDialog(() => isPreEdital = val);
                    },
                  ),
                  const SizedBox(height: 12),
                  if (!isPreEdital) ...[
                    OutlinedButton.icon(
                      icon: const Icon(Icons.calendar_today),
                      label: Text(
                        dataSelecionada == null
                            ? 'Selecionar Data da Prova'
                            : 'Data: ${dataSelecionada!.toIso8601String().substring(0, 10)}',
                      ),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: dataSelecionada ?? DateTime.now(),
                          firstDate: DateTime.now(),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) {
                          setStateDialog(() => dataSelecionada = picked);
                        }
                      },
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    widget.concurso['preEdital'] = isPreEdital;
                    widget.concurso['data_prova'] = isPreEdital
                        ? null
                        : dataSelecionada?.toIso8601String();

                    // Salvar alteração no SharedPreferences
                    final prefs = await AppStorage.getInstance();
                    final jsonConcursos = prefs.getString('ct_concursos');
                    if (jsonConcursos != null) {
                      List decoded = jsonDecode(jsonConcursos);
                      for (int i = 0; i < decoded.length; i++) {
                        if (decoded[i]['id'].toString() ==
                            widget.concurso['id'].toString()) {
                          decoded[i]['preEdital'] = isPreEdital;
                          decoded[i]['data_prova'] =
                              widget.concurso['data_prova'];
                        }
                      }
                      await prefs.setString(
                        'ct_concursos',
                        jsonEncode(decoded),
                      );
                    }

                    Navigator.pop(context);
                    setState(() {});
                  },
                  child: const Text('Salvar'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _construirCardEstatistica(
    String valor,
    String subtitulo,
    String titulo,
    IconData icone,
    Color corIcone,
  ) {
    return Container(
      width: 140,
      margin: const EdgeInsets.only(right: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).dividerColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(icone, color: corIcone, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  valor,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            titulo,
            style: const TextStyle(
              fontSize: 10,
              color: Colors.grey,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (subtitulo.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              subtitulo,
              style: const TextStyle(fontSize: 9, color: Colors.grey),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _abrirCronometro({String? materiaId, String? topicoId}) async {
    final idConcurso = widget.concurso['id'].toString();
    final resultado = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CronometroScreen(
          concursoIdInicial: idConcurso,
          materiaIdInicial: materiaId,
          topicoIdInicial: topicoId,
        ),
      ),
    );
    if (resultado == true) {
      await _carregarEdital();
    }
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
    if (resultado == true) {
      await _carregarEdital();
    }
  }

  // ── Vincular/reutilizar matéria de outro edital ──
  //
  // Abre uma busca com as matérias de TODOS os outros editais cadastrados
  // no dispositivo. Ao escolher uma, ela é CLONADA (com tópicos e
  // subtópicos) para dentro deste edital, com progresso próprio — não é
  // um vínculo "ao vivo": estudar aqui não afeta o edital de origem.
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

    String busca = '';

    final escolhida = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateSheet) {
            final termo = busca.trim().toLowerCase();
            final filtradas = termo.isEmpty
                ? candidatas
                : candidatas.where((c) {
                    final nomeMateria = ((c['materia'] as Map)['nome'] ?? '')
                        .toString()
                        .toLowerCase();
                    final nomeConcurso = (c['concursoNome'] as String)
                        .toLowerCase();
                    return nomeMateria.contains(termo) ||
                        nomeConcurso.contains(termo);
                  }).toList();

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: DraggableScrollableSheet(
                initialChildSize: 0.7,
                maxChildSize: 0.9,
                minChildSize: 0.4,
                expand: false,
                builder: (context, scrollController) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Vincular matéria existente',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'A matéria é copiada para este edital, com progresso próprio (não afeta o edital de origem).',
                        style: TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        decoration: const InputDecoration(
                          hintText: 'Buscar por matéria ou edital...',
                          prefixIcon: Icon(Icons.search),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: (v) => setStateSheet(() => busca = v),
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: filtradas.isEmpty
                            ? const Center(
                                child: Text(
                                  'Nenhuma matéria encontrada.',
                                  style: TextStyle(color: Colors.grey),
                                ),
                              )
                            : ListView.builder(
                                controller: scrollController,
                                itemCount: filtradas.length,
                                itemBuilder: (context, index) {
                                  final candidata = filtradas[index];
                                  final materia = candidata['materia'] as Map;
                                  final materiaId = materia['id'].toString();
                                  final jaVinculada = jaVinculadas.contains(
                                    materiaId,
                                  );
                                  return ListTile(
                                    dense: true,
                                    leading: const Icon(Icons.link, size: 18),
                                    title: Text(
                                      materia['nome'] ?? 'Matéria',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    subtitle: Text(
                                      candidata['concursoNome'] as String,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    trailing: jaVinculada
                                        ? const Text(
                                            'Já vinculada',
                                            style: TextStyle(
                                              fontSize: 10,
                                              color: Colors.grey,
                                            ),
                                          )
                                        : null,
                                    enabled: !jaVinculada,
                                    onTap: jaVinculada
                                        ? null
                                        : () =>
                                              Navigator.pop(context, candidata),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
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
    String titulo =
        widget.concurso['titulo'] ?? widget.concurso['nome'] ?? 'Edital';
    String diasProva = _calcularDiasProva();

    String horasEstudadas = _formatarTempo(_totalSegundosConcurso);
    String questoesResolvidas = _totalResolvidasConcurso > 0
        ? _totalResolvidasConcurso.toString()
        : '0';
    String taxaAcertos = _totalResolvidasConcurso > 0
        ? '${((_totalAcertosConcurso / _totalResolvidasConcurso) * 100).toStringAsFixed(0)}%'
        : '—';
    String topicosConcluidosStr =
        '$_totalTopicosConcluidosConcurso/$_totalTopicosConcurso';

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titulo,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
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
            icon: const Icon(Icons.calendar_today_outlined),
            tooltip: 'Cronograma Inteligente',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => TelaCronograma(concurso: widget.concurso),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.assignment_outlined),
            tooltip: 'Simulados',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => TelaSimulados(concurso: widget.concurso),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.trending_up_outlined),
            tooltip: 'Progresso Simulados',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) =>
                    TelaDashboardSimulados(concurso: widget.concurso),
              ),
            ),
          ),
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
          IconButton(
            icon: const Icon(Icons.refresh_outlined),
            tooltip: 'Revisões',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => TelaRevisoes(concurso: widget.concurso),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.style_outlined),
            tooltip: 'Flashcards',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) =>
                    TelaFlashcardsMobile(concurso: widget.concurso),
              ),
            ),
          ),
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
                  SliverToBoxAdapter(
                    child: Container(
                      height: 100,
                      margin: const EdgeInsets.fromLTRB(16, 16, 0, 16),
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          _construirCardEstatistica(
                            horasEstudadas,
                            '',
                            'HORAS ESTUDADAS',
                            Icons.timer_outlined,
                            Colors.blue,
                          ),
                          _construirCardEstatistica(
                            questoesResolvidas,
                            '',
                            'QUESTÕES RESOLVIDAS',
                            Icons.checklist,
                            Colors.deepPurpleAccent,
                          ),
                          _construirCardEstatistica(
                            taxaAcertos,
                            '',
                            'TAXA DE ACERTOS',
                            Icons.track_changes,
                            Colors.redAccent,
                          ),
                          _construirCardEstatistica(
                            topicosConcluidosStr,
                            '',
                            'TÓPICOS CONCLUÍDOS',
                            Icons.check_box_outlined,
                            Colors.green,
                          ),
                        ],
                      ),
                    ),
                  ),

                  if (_segundosNaoAtribuidos > 0)
                    SliverToBoxAdapter(
                      child: Container(
                        margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.orange.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.orange.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.info_outline,
                              size: 16,
                              color: Colors.orange,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${_formatarTempo(_segundosNaoAtribuidos)} contabilizados no total, mas sem matéria identificada. Sincronize novamente para corrigir a atribuição.',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: const [
                              Text(
                                'Matérias',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                'Toque para ver os tópicos',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey,
                                ),
                              ),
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
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      Theme.of(context).brightness ==
                                          Brightness.dark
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
                    ),
                  ),

                  if (_materiasDesteConcurso.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(32.0),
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
                              label: const Text(
                                'Ou vincule uma matéria de outro edital',
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final materia = _materiasDesteConcurso[index];
                        String nomeMateria =
                            materia['nome'] ??
                            materia['titulo'] ??
                            'Matéria sem nome';
                        final vinculada = materia['origemMateriaId'] != null;

                        int segundos = materia['_segundos'] ?? 0;
                        int resolvidas = materia['_resolvidas'] ?? 0;
                        int acertos = materia['_acertos'] ?? 0;
                        int topicosConc = materia['_topicosConcluidos'] ?? 0;
                        int topicosTotal = materia['_topicosTotal'] ?? 0;

                        String tempo = _formatarTempo(segundos);
                        String acertosStr = resolvidas > 0
                            ? '${((acertos / resolvidas) * 100).toStringAsFixed(0)}%'
                            : '—';
                        double progresso = topicosTotal > 0
                            ? (topicosConc / topicosTotal)
                            : 0.0;

                        return Card(
                          margin: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 6,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: BorderSide(
                              color: Theme.of(context).dividerColor,
                            ),
                          ),
                          elevation: 0,
                          color: Theme.of(context).cardColor,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => _abrirMateria(materia),
                            child: Padding(
                              padding: const EdgeInsets.all(14.0),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                nomeMateria,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 13,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            if (vinculada) ...[
                                              const SizedBox(width: 6),
                                              Tooltip(
                                                message:
                                                    'Matéria vinculada de outro edital',
                                                child: Icon(
                                                  Icons.link,
                                                  size: 13,
                                                  color: Colors.blueAccent
                                                      .withValues(alpha: 0.7),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            _miniDadoMat('TEMPO', tempo),
                                            const SizedBox(width: 16),
                                            _miniDadoMat(
                                              'QUESTÕES',
                                              resolvidas > 0
                                                  ? resolvidas.toString()
                                                  : '—',
                                            ),
                                            const SizedBox(width: 16),
                                            _miniDadoMat('ACERTOS', acertosStr),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      IconButton(
                                        icon: const Icon(
                                          Icons.play_circle_fill,
                                          color: Color(0xFF27ae60),
                                          size: 26,
                                        ),
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        tooltip: 'Iniciar estudo desta matéria',
                                        onPressed: () => _abrirCronometro(
                                          materiaId: materia['id'].toString(),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        '$topicosConc/$topicosTotal',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      SizedBox(
                                        width: 60,
                                        child: LinearProgressIndicator(
                                          value: progresso,
                                          backgroundColor: Theme.of(
                                            context,
                                          ).dividerColor,
                                          color: Colors.blue,
                                          minHeight: 4,
                                          borderRadius: BorderRadius.circular(
                                            2,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }, childCount: _materiasDesteConcurso.length),
                    ),

                  const SliverToBoxAdapter(child: SizedBox(height: 32)),
                ],
              ),
            ),
    );
  }

  Widget _miniDadoMat(String label, String valor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 8,
            color: Colors.grey,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          valor,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

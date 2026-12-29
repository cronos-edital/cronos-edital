import 'package:cronos_edital/servicos/vinculo_materias_service.dart';
import '../app_theme.dart';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:open_file/open_file.dart';
import '../cronometro_screen.dart';
import '../servicos/recursos_service.dart';
import '../db/app_storage.dart';
import '../log_utils.dart';

class TelaMateriaDetalhes extends StatefulWidget {
  final String nomeMateria;
  final String? concursoId;
  final String? materiaId;
  final List<Map<String, dynamic>> topicos;
  final List<dynamic> subtopicos;
  final List<dynamic> questoes;
  final int totalSegundos;
  final int totalResolvidas;
  final int totalAcertos;

  const TelaMateriaDetalhes({
    super.key,
    required this.nomeMateria,
    this.concursoId,
    this.materiaId,
    this.topicos = const [],
    this.subtopicos = const [],
    this.questoes = const [],
    this.totalSegundos = 0,
    this.totalResolvidas = 0,
    this.totalAcertos = 0,
    this.onAlterado,
  });

  /// Quando presente, a matéria é um painel dentro do edital (computador):
  /// não há o que desempilhar e as mudanças são avisadas por aqui.
  final VoidCallback? onAlterado;

  @override
  State<TelaMateriaDetalhes> createState() => _TelaMateriaDetalhesState();
}

class _TelaMateriaDetalhesState extends State<TelaMateriaDetalhes> {
  List<Map<String, dynamic>> _recursosDaMateria = [];
  bool _houveAlteracao = false;

  // Listas locais mutáveis para refletir a marcação em tempo real na tela
  List<Map<String, dynamic>> _topicosLocais = [];
  List<Map<String, dynamic>> _subtopicosLocais = [];

  @override
  void initState() {
    super.initState();
    // Clona os dados recebidos para podermos editá-los localmente
    _topicosLocais = widget.topicos
        .map((t) => Map<String, dynamic>.from(t))
        .toList();
    _subtopicosLocais = widget.subtopicos
        .whereType<Map>()
        .map((s) => Map<String, dynamic>.from(s))
        .toList();

    _carregarRecursosVinculados();
  }

  Future<void> _carregarRecursosVinculados() async {
    if (widget.materiaId == null || widget.materiaId!.isEmpty) return;
    try {
      final recursos = await RecursosService.listarRecursos(
        materiaId: widget.materiaId,
      );
      if (mounted) {
        setState(() {
          _recursosDaMateria = recursos;
        });
      }
    } catch (e) {
      // Falha ao listar recursos vinculados: a tela segue sem essa seção
      // em vez de travar a exibição do resto da matéria.
      logErroTratado('TelaMateriaDetalhes._carregarRecursosVinculados', e);
    }
  }

  // Alterna o status do TÓPICO e salva no banco
  Future<void> _alternarTopico(String topicoId, bool statusAtual) async {
    final novoStatus = !statusAtual;

    setState(() {
      _houveAlteracao = true;
      for (var t in _topicosLocais) {
        if (t['id'].toString() == topicoId) {
          t['estudado'] = novoStatus;
        }
      }
    });

    final prefs = await AppStorage.getInstance();
    final jsonStr = prefs.getString('ct_topicos');
    if (jsonStr != null && jsonStr.isNotEmpty) {
      List<dynamic> dbTopicos = jsonDecode(jsonStr);
      bool mudou = false;
      for (var t in dbTopicos) {
        if (t is Map && t['id'].toString() == topicoId) {
          t['estudado'] = novoStatus;
          mudou = true;
          break;
        }
      }
      if (mudou) {
        await prefs.setString('ct_topicos', jsonEncode(dbTopicos));
        // Matérias vinculadas entre editais compartilham o progresso.
        await VinculoMateriasService.propagarTopicoEstudado(
          topicoId,
          novoStatus,
        );
        widget.onAlterado?.call();
      }
    }
  }

  // Alterna o status do SUBTÓPICO e salva no banco
  Future<void> _alternarSubtopico(String subtopicoId, bool statusAtual) async {
    final novoStatus = !statusAtual;

    setState(() {
      _houveAlteracao = true;
      for (var s in _subtopicosLocais) {
        if (s['id'].toString() == subtopicoId) {
          s['estudado'] = novoStatus;
        }
      }
    });

    final prefs = await AppStorage.getInstance();
    final jsonStr = prefs.getString('ct_subtopicos');
    if (jsonStr != null && jsonStr.isNotEmpty) {
      List<dynamic> dbSubs = jsonDecode(jsonStr);
      bool mudou = false;
      for (var s in dbSubs) {
        if (s is Map && s['id'].toString() == subtopicoId) {
          s['estudado'] = novoStatus;
          mudou = true;
          break;
        }
      }
      if (mudou) {
        await prefs.setString('ct_subtopicos', jsonEncode(dbSubs));
        await VinculoMateriasService.propagarSubtopicoEstudado(
          subtopicoId,
          novoStatus,
        );
      }
    }
  }

  Future<void> _abrirCronometro(
    BuildContext context, {
    String? topicoId,
  }) async {
    final resultado = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CronometroScreen(
          concursoIdInicial: widget.concursoId,
          materiaIdInicial: widget.materiaId,
          topicoIdInicial: topicoId,
        ),
      ),
    );
    if (resultado == true && context.mounted) {
      // Se estudou, força o Edital a recarregar as estatísticas voltando "true"
      final onAlterado = widget.onAlterado;
      if (onAlterado != null) {
        onAlterado();
      } else {
        Navigator.pop(context, true);
      }
    }
  }

  Future<void> _abrirArquivoRecurso(String? caminho) async {
    if (caminho == null || caminho.isEmpty) return;
    try {
      final arquivo = File(caminho);
      if (await arquivo.exists()) {
        await OpenFile.open(caminho);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'O arquivo original não foi encontrado no dispositivo.',
              ),
            ),
          );
        }
      }
    } catch (e) {
      // Usuário já vê a mensagem de erro na SnackBar abaixo; loga também
      // para investigar falhas recorrentes ao abrir o arquivo do recurso.
      logErroTratado('TelaMateriaDetalhes._abrirArquivoRecurso', e);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erro ao abrir arquivo: $e')));
      }
    }
  }

  String _formatarTempo(int segundos) {
    if (segundos <= 0) return '0min';
    int minutos = segundos ~/ 60;
    if (minutos < 60) return '${minutos}min';
    int h = minutos ~/ 60;
    int m = minutos % 60;
    return m == 0 ? '${h}h' : '${h}h${m}min';
  }

  List<Map<String, dynamic>> _subtopicosDoTopico(String topicoId) {
    return _subtopicosLocais
        .where((s) => (s['topicoId'] ?? '').toString() == topicoId)
        .toList();
  }

  List<Map<String, dynamic>> _recursosDoTopico(String topicoId) {
    return _recursosDaMateria.where((r) {
      final topicoIds = r['topicoIds'];
      if (topicoIds is List) {
        return topicoIds.map((id) => id.toString()).contains(topicoId);
      }
      // Compatibilidade com recursos salvos antes da migração para listas.
      return (r['topicoId'] ?? '').toString() == topicoId;
    }).toList();
  }

  Map<String, int> _statsDoTopico(String topicoId) {
    int resolvidas = 0;
    int acertos = 0;
    for (final q in widget.questoes.whereType<Map>()) {
      if ((q['topicoId'] ?? '').toString() == topicoId) {
        resolvidas += int.tryParse(q['resolvidas']?.toString() ?? '0') ?? 0;
        acertos += int.tryParse(q['acertos']?.toString() ?? '0') ?? 0;
      }
    }
    return {'resolvidas': resolvidas, 'acertos': acertos};
  }

  Widget _construirEstatisticaBox(String valor, String rotulo) {
    return Column(
      children: [
        Text(
          valor,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          rotulo.toUpperCase(),
          style: const TextStyle(
            fontSize: 10,
            color: Colors.grey,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Calcula o progresso visual em tempo real baseado na lista local
    final topicosConcluidos = _topicosLocais
        .where((t) => t['estudado'] == true)
        .length;
    final totalTopicos = _topicosLocais.length;
    final progresso = totalTopicos > 0 ? topicosConcluidos / totalTopicos : 0.0;
    final taxaAcertos = widget.totalResolvidas > 0
        ? '${((widget.totalAcertos / widget.totalResolvidas) * 100).toStringAsFixed(0)}%'
        : '—';

    final topicosOrdenados = List<Map<String, dynamic>>.from(_topicosLocais)
      ..sort((a, b) {
        final ea = a['estudado'] == true;
        final eb = b['estudado'] == true;
        if (ea != eb) return ea ? 1 : -1;
        return (a['nome'] ?? '').toString().compareTo(
          (b['nome'] ?? '').toString(),
        );
      });

    final embutida = widget.onAlterado != null;

    return PopScope(
      canPop: embutida,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        // Retorna "_houveAlteracao" para que a tela do Edital saiba se precisa recalcular as estatísticas
        Navigator.pop(context, _houveAlteracao);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.nomeMateria, style: const TextStyle(fontSize: 16)),
          elevation: 1,
          automaticallyImplyLeading: false,
          leading: embutida
              ? null
              : IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => Navigator.pop(context, _houveAlteracao),
                ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: null,
          onPressed: () => _abrirCronometro(context),
          backgroundColor: context.cores.sucesso,
          icon: const Icon(Icons.play_arrow),
          label: const Text('Estudar esta matéria'),
        ),
        body: SingleChildScrollView(
          child: Column(
            children: [
              // Painel de Progresso
              Container(
                color: Theme.of(context).cardColor,
                padding: const EdgeInsets.all(16),
                margin: const EdgeInsets.only(bottom: 12),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Progresso',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '$topicosConcluidos / $totalTopicos tópicos',
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: progresso,
                      backgroundColor: Theme.of(context).dividerColor,
                      color: context.cores.marca,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    const Divider(height: 32),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _construirEstatisticaBox(
                          _formatarTempo(widget.totalSegundos),
                          'Horas',
                        ),
                        _construirEstatisticaBox(
                          widget.totalResolvidas.toString(),
                          'Questões',
                        ),
                        _construirEstatisticaBox(taxaAcertos, 'Acertos'),
                      ],
                    ),
                  ],
                ),
              ),

              // Lista de Tópicos
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TÓPICOS (${topicosOrdenados.length})',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (topicosOrdenados.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Text(
                            'Nenhum tópico cadastrado para esta matéria.',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ),
                      )
                    else
                      ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: topicosOrdenados.length,
                        itemBuilder: (context, index) {
                          final topico = topicosOrdenados[index];
                          final topicoId = topico['id'].toString();
                          final nomeTopico =
                              topico['nome'] ??
                              topico['titulo'] ??
                              'Tópico sem nome';
                          final estudado = topico['estudado'] == true;
                          final subs = _subtopicosDoTopico(topicoId);
                          final recursosTopico = _recursosDoTopico(topicoId);
                          final stats = _statsDoTopico(topicoId);
                          final resolvidasTopico = stats['resolvidas'] ?? 0;
                          final acertosTopico = stats['acertos'] ?? 0;
                          final taxaTopico = resolvidasTopico > 0
                              ? '${((acertosTopico / resolvidasTopico) * 100).toStringAsFixed(0)}%'
                              : '—';

                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            elevation: 1,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                              side: BorderSide(
                                color: estudado
                                    ? context.cores.sucesso.withValues(
                                        alpha: 0.3,
                                      )
                                    : Colors.transparent,
                              ),
                            ),
                            child: ExpansionTile(
                              title: Text(
                                nomeTopico,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: estudado
                                      ? context.cores.sucesso
                                      : null,
                                ),
                              ),
                              subtitle:
                                  subs.isNotEmpty || recursosTopico.isNotEmpty
                                  ? Text(
                                      '${subs.length} subtópico(s) • ${recursosTopico.length} arquivo(s)',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey,
                                      ),
                                    )
                                  : null,
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (resolvidasTopico > 0) ...[
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: context.cores.sucesso.withValues(
                                          alpha: 0.1,
                                        ),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        taxaTopico,
                                        style: TextStyle(
                                          color: context.cores.sucesso,
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  IconButton(
                                    icon: Icon(
                                      Icons.play_circle_outline,
                                      color: context.cores.sucesso,
                                    ),
                                    tooltip: 'Iniciar estudo deste tópico',
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    onPressed: () => _abrirCronometro(
                                      context,
                                      topicoId: topicoId,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  // [CORREÇÃO] Botão de check do Tópico, agora funcional
                                  IconButton(
                                    icon: Icon(
                                      estudado
                                          ? Icons.check_circle
                                          : Icons.check_circle_outline,
                                      color: estudado
                                          ? context.cores.sucesso
                                          : Colors.grey,
                                    ),
                                    tooltip: estudado
                                        ? 'Desmarcar como concluído'
                                        : 'Marcar como concluído',
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    onPressed: () =>
                                        _alternarTopico(topicoId, estudado),
                                  ),
                                ],
                              ),
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(16),
                                  width: double.infinity,
                                  color:
                                      Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? Colors.white.withValues(alpha: 0.03)
                                      : Colors.grey.shade50,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          const Text(
                                            'Questões',
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12,
                                            ),
                                          ),
                                          Text(
                                            resolvidasTopico > 0
                                                ? 'Resolvidas: $resolvidasTopico  •  Acertos: $acertosTopico'
                                                : 'Nenhuma questão registrada',
                                            style: const TextStyle(
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),

                                      if (recursosTopico.isNotEmpty) ...[
                                        const Divider(height: 24),
                                        Text(
                                          'MATERIAIS E PDFS DO TÓPICO',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: context.cores.marca,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        ...recursosTopico.map((recurso) {
                                          return Container(
                                            margin: const EdgeInsets.only(
                                              bottom: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: context.cores.marca
                                                  .withValues(alpha: 0.05),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              border: Border.all(
                                                color: context.cores.marca
                                                    .withValues(alpha: 0.2),
                                              ),
                                            ),
                                            child: ListTile(
                                              dense: true,
                                              leading: Icon(
                                                recurso['tipo'] == 'pdf'
                                                    ? Icons.picture_as_pdf
                                                    : Icons.note,
                                                color: recurso['tipo'] == 'pdf'
                                                    ? context.cores.erro
                                                    : context.cores.marca,
                                                size: 20,
                                              ),
                                              title: Text(
                                                recurso['nome'] ?? 'Arquivo',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 12,
                                                ),
                                              ),
                                              subtitle:
                                                  (recurso['descricao'] ?? '')
                                                      .isNotEmpty
                                                  ? Text(
                                                      recurso['descricao'],
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontSize: 10,
                                                      ),
                                                    )
                                                  : null,
                                              trailing: IconButton(
                                                icon: Icon(
                                                  Icons.open_in_new,
                                                  size: 16,
                                                  color: context.cores.marca,
                                                ),
                                                tooltip: 'Abrir arquivo',
                                                onPressed: () =>
                                                    _abrirArquivoRecurso(
                                                      recurso['caminhoLocal'],
                                                    ),
                                              ),
                                            ),
                                          );
                                        }),
                                      ],

                                      if (subs.isNotEmpty) ...[
                                        const Divider(height: 24),
                                        const Text(
                                          'SUBTÓPICOS',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.grey,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        ...subs.map((sub) {
                                          final subEstudado =
                                              sub['estudado'] == true;
                                          return ListTile(
                                            dense: true,
                                            contentPadding: EdgeInsets.zero,
                                            leading: const Icon(
                                              Icons.subdirectory_arrow_right,
                                              size: 16,
                                            ),
                                            title: Text(
                                              sub['nome'] ??
                                                  sub['titulo'] ??
                                                  'Subtópico',
                                              style: const TextStyle(
                                                fontSize: 13,
                                              ),
                                            ),
                                            // [CORREÇÃO] Botão de check do Subtópico, agora funcional
                                            trailing: IconButton(
                                              icon: Icon(
                                                subEstudado
                                                    ? Icons.check_circle
                                                    : Icons
                                                          .check_circle_outline,
                                                size: 18,
                                                color: subEstudado
                                                    ? context.cores.sucesso
                                                    : Colors.grey,
                                              ),
                                              padding: EdgeInsets.zero,
                                              constraints:
                                                  const BoxConstraints(),
                                              onPressed: () =>
                                                  _alternarSubtopico(
                                                    sub['id'].toString(),
                                                    subEstudado,
                                                  ),
                                            ),
                                          );
                                        }),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 80),
            ],
          ),
        ),
      ),
    );
  }
}

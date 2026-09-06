import 'package:flutter/material.dart';
import 'package:tracker_editais/servicos/agrupador_materias_service.dart';
import 'package:tracker_editais/servicos/vinculo_materias_service.dart';

class TelaMateriasAgrupadas extends StatefulWidget {
  const TelaMateriasAgrupadas({super.key});

  @override
  State<TelaMateriasAgrupadas> createState() => _TelaMateriasAgrupadasState();
}

class _TelaMateriasAgrupadasState extends State<TelaMateriasAgrupadas>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _carregando = true;
  List<GrupoMateriaSimilar> _gruposSimilares = [];
  Map<String, ConteudoConcurso> _materiasAgrupadas = {};
  String? _mensagemSucesso;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _carregarDados();
  }

  Future<void> _carregarDados() async {
    setState(() => _carregando = true);
    try {
      final similares =
          await AgrupadorMateriasService.obterGruposMateriaSimilar();
      final agrupadas = await AgrupadorMateriasService.obterMateriasAgrupadas();

      setState(() {
        _gruposSimilares = similares;
        _materiasAgrupadas = agrupadas;
        _carregando = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao carregar matérias: $e')),
        );
      }
      setState(() => _carregando = false);
    }
  }

  Future<void> _vincularMateria(
    String materiaOrigemId,
    String materiaOrigemNome,
    String concursoDestinoId,
    String concursoDestinoNome,
  ) async {
    try {
      final resultado = await VinculoMateriasService.vincularMateria(
        materiaOrigemId: materiaOrigemId,
        concursoDestinoId: concursoDestinoId,
      );

      if (resultado != null) {
        setState(() {
          _mensagemSucesso =
              '✅ "$materiaOrigemNome" vinculada com sucesso a $concursoDestinoNome!';
        });
        _mostrarSnackBar('✅ Matéria vinculada com sucesso!', Colors.green);
        await Future.delayed(const Duration(milliseconds: 500));
        _carregarDados();
      } else {
        _mostrarSnackBar(
          '⚠️ Não foi possível vincular. Matéria pode já estar vinculada.',
          Colors.orange,
        );
      }
    } catch (e) {
      _mostrarSnackBar('❌ Erro ao vincular: $e', Colors.red);
    }
  }

  void _mostrarSnackBar(String mensagem, Color cor) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensagem),
        backgroundColor: cor,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gerenciador de Matérias'),
        elevation: 2,
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.list), text: 'Todas as Matérias'),
            Tab(icon: Icon(Icons.link), text: 'Sugestões de Vínculo'),
          ],
        ),
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _construirAbaTodasMaterias(),
                _construirAbaSugestoesVinculo(),
              ],
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _carregarDados,
        tooltip: 'Recarregar',
        child: const Icon(Icons.refresh),
      ),
    );
  }

  Widget _construirAbaTodasMaterias() {
    if (_materiasAgrupadas.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.school_outlined, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              'Nenhuma matéria encontrada',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text('Sincronize seus editais para ver as matérias'),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: _materiasAgrupadas.length,
      itemBuilder: (context, index) {
        final concursoId = _materiasAgrupadas.keys.elementAt(index);
        final conteudo = _materiasAgrupadas[concursoId]!;

        return _construirCardConcurso(conteudo);
      },
    );
  }

  Widget _construirCardConcurso(ConteudoConcurso conteudo) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      elevation: 2,
      child: ExpansionTile(
        title: Text(
          conteudo.concursoNome,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        subtitle: Text(
          '${conteudo.banca} • ${conteudo.materias.length} matéria(s)',
          style: TextStyle(color: Colors.grey[600], fontSize: 12),
        ),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Colors.blue.shade100,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Center(
            child: Text(
              '${conteudo.materias.length}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.blue,
              ),
            ),
          ),
        ),
        children: conteudo.materias.map((materia) {
          return _construirItemMateria(materia, conteudo);
        }).toList(),
      ),
    );
  }

  Widget _construirItemMateria(
    MateriaDados materia,
    ConteudoConcurso conteudo,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade300),
          borderRadius: BorderRadius.circular(8),
          color: Colors.grey.shade50,
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        materia.nome,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        children: [
                          _construirBadge(materia.banca, Colors.blue),
                          _construirBadge(
                            '${materia.topicos.length} tópicos',
                            Colors.green,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (materia.topicos.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 8),
              const Text(
                'Tópicos:',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: materia.topicos.take(5).map((topico) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade100,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      topico,
                      style: const TextStyle(fontSize: 11),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
              ),
              if (materia.topicos.length > 5)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '+${materia.topicos.length - 5} mais',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey[600],
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _construirAbaSugestoesVinculo() {
    if (_gruposSimilares.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.check_circle_outline,
              size: 64,
              color: Colors.green[300],
            ),
            const SizedBox(height: 16),
            Text(
              'Nenhuma matéria similar encontrada',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text('Suas matérias já estão bem organizadas!'),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: _gruposSimilares.length,
      itemBuilder: (context, index) {
        final grupo = _gruposSimilares[index];
        return _construirCardSugestao(grupo);
      },
    );
  }

  Widget _construirCardSugestao(GrupoMateriaSimilar grupo) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      elevation: 2,
      color: Colors.amber.shade50,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade300,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '💡 ${grupo.percentualSimilaridade}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    grupo.nomePrincipal,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Matérias similares encontradas:',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 8),
            ...grupo.materias.map((materia) {
              return _construirItemSugestao(materia, grupo);
            }),
          ],
        ),
      ),
    );
  }

  Widget _construirItemSugestao(
    MateriaDados materia,
    GrupoMateriaSimilar grupo,
  ) {
    return StatefulBuilder(
      builder: (context, setStateItem) {
        bool vinculando = false;
        bool jaVinculado = false;
        String? erroVinculo;

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade300),
              borderRadius: BorderRadius.circular(8),
              color: Colors.white,
            ),
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            materia.nome,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  materia.concursoNome,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey[700],
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Wrap(
                      spacing: 4,
                      children: [_construirBadge(materia.banca, Colors.blue)],
                    ),
                  ],
                ),
                if (materia.topicos.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: materia.topicos.take(3).map((topico) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green.shade100,
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Text(
                          topico,
                          style: const TextStyle(fontSize: 10),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: vinculando || jaVinculado
                            ? null
                            : () async {
                                setStateItem(() => vinculando = true);
                                try {
                                  final destinoId =
                                      grupo.concursoId ??
                                      grupo.concursoDestinoId;
                                  final destinoNome = grupo.concursoDestinoNome;

                                  final resultado =
                                      await VinculoMateriasService.vincularMateria(
                                        materiaOrigemId: materia.id,
                                        concursoDestinoId: destinoId,
                                      );

                                  if (resultado != null) {
                                    setStateItem(() => jaVinculado = true);
                                    _vincularMateria(
                                      materia.id,
                                      materia.nome,
                                      destinoId,
                                      destinoNome,
                                    );
                                    await Future.delayed(
                                      const Duration(seconds: 2),
                                    );
                                    if (mounted) {
                                      setStateItem(() {
                                        vinculando = false;
                                        jaVinculado = false;
                                      });
                                    }
                                  } else {
                                    setStateItem(
                                      () => erroVinculo =
                                          'Matéria já vinculada neste concurso',
                                    );
                                  }
                                } catch (e) {
                                  setStateItem(
                                    () => erroVinculo = e.toString(),
                                  );
                                } finally {
                                  setStateItem(() => vinculando = false);
                                }
                              },
                        icon: vinculando
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : Icon(
                                jaVinculado ? Icons.check_circle : Icons.link,
                                size: 18,
                              ),
                        label: Text(
                          jaVinculado
                              ? '✅ Vinculado!'
                              : vinculando
                              ? 'Vinculando...'
                              : '🔗 Vincular Agora',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: jaVinculado
                              ? Colors.grey
                              : Colors.green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.info_outline, size: 20),
                      tooltip: 'Ver detalhes completos da matéria',
                      onPressed: vinculando || jaVinculado
                          ? null
                          : () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    '${materia.nome} - ${materia.topicos.length} tópicos',
                                  ),
                                ),
                              );
                            },
                    ),
                  ],
                ),
                if (erroVinculo != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.red.shade100,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: Colors.red.shade300),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.error_outline,
                          color: Colors.red.shade700,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            erroVinculo!,
                            style: TextStyle(
                              color: Colors.red.shade700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: Icon(
                            Icons.close,
                            color: Colors.red.shade700,
                            size: 18,
                          ),
                          onPressed: () =>
                              setStateItem(() => erroVinculo = null),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _construirBadge(String texto, Color cor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: cor, width: 1),
      ),
      child: Text(
        texto,
        style: TextStyle(fontSize: 11, color: cor, fontWeight: FontWeight.w500),
      ),
    );
  }
}

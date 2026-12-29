part of 'tela_biblioteca.dart';

extension _BibliotecaDialogos on _TelaBibliotecaState {
  bool _ehLinkYoutubeValido(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return false;
    final host = uri.host.toLowerCase();
    return host == 'youtube.com' ||
        host.endsWith('.youtube.com') ||
        host == 'youtu.be' ||
        host.endsWith('.youtu.be');
  }

  /// Qualquer link http/https: site, aula online, material de apoio.
  Future<void> _adicionarLink() async {
    final tituloController = TextEditingController();
    final urlController = TextEditingController();

    final avancar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('🔗 Link'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: tituloController,
              decoration: const InputDecoration(
                labelText: 'Título',
                hintText: 'Ex: Lei 8.112 no Planalto',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: urlController,
              decoration: const InputDecoration(
                labelText: 'Endereço (https://...)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              keyboardType: TextInputType.url,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Avançar'),
          ),
        ],
      ),
    );
    if (avancar != true || !mounted) return;

    var url = urlController.text.trim();
    if (url.isNotEmpty && !url.contains('://')) url = 'https://$url';
    final titulo = tituloController.text.trim();
    if (RecursosService.linkSeguro(url) == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Link inválido. Use um endereço http ou https.'),
        ),
      );
      return;
    }
    if (titulo.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('⚠️ Dê um título ao link.')));
      return;
    }
    _mostrarDialogAdicionarRecurso(
      nomeArquivo: titulo,
      caminhoLocal: url,
      tipo: 'link',
      origem: 'web',
    );
  }

  Future<void> _adicionarLinkYoutube() async {
    final tituloController = TextEditingController();
    final urlController = TextEditingController();

    final avancar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('📺 Vídeo do YouTube'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: tituloController,
              decoration: const InputDecoration(
                labelText: 'Título do vídeo',
                hintText: 'Ex: Aula 03 - Crase',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: urlController,
              decoration: const InputDecoration(
                labelText: 'Link do YouTube',
                hintText: 'https://www.youtube.com/watch?v=...',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              keyboardType: TextInputType.url,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Avançar'),
          ),
        ],
      ),
    );

    if (avancar != true || !mounted) return;

    final url = urlController.text.trim();
    final titulo = tituloController.text.trim();

    if (!_ehLinkYoutubeValido(url)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            '⚠️ Link inválido. Cole um link do YouTube '
            '(youtube.com ou youtu.be).',
          ),
        ),
      );
      return;
    }
    if (titulo.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('⚠️ Dê um título pro vídeo.')),
      );
      return;
    }

    _mostrarDialogAdicionarRecurso(
      nomeArquivo: titulo,
      caminhoLocal: url,
      tipo: 'video',
      origem: 'youtube',
    );
  }

  Future<List<Map<String, dynamic>>> _carregarTopicosDaMateria(
    String materiaId,
  ) async {
    try {
      final prefs = await AppStorage.getInstance();
      final topicosJson = prefs.getString('ct_topicos') ?? '[]';
      final lista = jsonDecode(topicosJson) as List;
      return lista
          .whereType<Map>()
          .where(
            (t) =>
                (t['materiaId'] ?? t['materia_id'] ?? '').toString() ==
                materiaId,
          )
          .map((t) => Map<String, dynamic>.from(t))
          .toList();
    } catch (e) {
      // Cache de tópicos corrompido: trata como vazio — o diálogo de
      // vínculo simplesmente fica sem opções de tópico pra essa matéria.
      logErroTratado('TelaBiblioteca._carregarTopicosDaMateria', e);
      return [];
    }
  }

  void _mostrarDialogAdicionarRecurso({
    required String nomeArquivo,
    required String caminhoLocal,
    required String tipo,
    String? origem,
    String? conteudoBase64,
    String? mimeType,
    int? tamanhoBytes,
  }) async {
    Map<String, ConteudoConcurso> concursosAgrupados = {};
    try {
      concursosAgrupados =
          await AgrupadorMateriasService.obterMateriasAgrupadas();
    } catch (e) {
      // Falha ao carregar a árvore de concursos/matérias: o diálogo segue
      // aberto, só fica sem essas opções de vínculo pré-carregadas.
      logErroTratado('TelaBiblioteca._mostrarDialogAdicionarRecurso', e);
    }

    String? concursoIdSelecionado;
    String? materiaIdSelecionado;
    String? topicoIdSelecionado;
    List<Map<String, dynamic>> topicosDisponiveis = [];
    final descricaoController = TextEditingController();

    if (!mounted) return;

    await showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateDialog) {
          List<MateriaDados> materiasDisponiveis = [];
          if (concursoIdSelecionado != null &&
              concursosAgrupados.containsKey(concursoIdSelecionado)) {
            materiasDisponiveis =
                concursosAgrupados[concursoIdSelecionado]!.materias;
          }

          return AlertDialog(
            title: const Text('Adicionar Recurso'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Arquivo: $nomeArquivo',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 16),

                  // 1. Edital
                  const Text(
                    '1. Selecionar Edital:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  DropdownButton<String?>(
                    value: concursoIdSelecionado,
                    isExpanded: true,
                    hint: const Text('Selecione o edital'),
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('Nenhum edital específico'),
                      ),
                      ...concursosAgrupados.entries.map((entry) {
                        final conteudo = entry.value;
                        return DropdownMenuItem(
                          value: conteudo.concursoId,
                          child: Text(
                            '${conteudo.concursoNome} (${conteudo.banca})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }),
                    ],
                    onChanged: (v) {
                      setStateDialog(() {
                        concursoIdSelecionado = v;
                        materiaIdSelecionado = null;
                        topicoIdSelecionado = null;
                        topicosDisponiveis = [];
                      });
                    },
                  ),

                  const SizedBox(height: 16),

                  // 2. Matéria
                  const Text(
                    '2. Selecionar Matéria:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  DropdownButton<String?>(
                    value: materiaIdSelecionado,
                    isExpanded: true,
                    hint: Text(
                      concursoIdSelecionado == null
                          ? 'Primeiro selecione um edital'
                          : 'Selecione a matéria',
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('Nenhuma matéria específica'),
                      ),
                      ...materiasDisponiveis.map(
                        (m) => DropdownMenuItem(
                          value: m.id,
                          child: Text(m.nome, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ],
                    onChanged: concursoIdSelecionado == null
                        ? null
                        : (v) async {
                            setStateDialog(() {
                              materiaIdSelecionado = v;
                              topicoIdSelecionado = null;
                              topicosDisponiveis = [];
                            });
                            if (v != null) {
                              final topicos = await _carregarTopicosDaMateria(
                                v,
                              );
                              setStateDialog(
                                () => topicosDisponiveis = topicos,
                              );
                            }
                          },
                  ),

                  const SizedBox(height: 16),

                  // 3. Tópico
                  const Text(
                    '3. Selecionar Tópico (Opcional):',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  DropdownButton<String?>(
                    value: topicoIdSelecionado,
                    isExpanded: true,
                    hint: Text(
                      materiaIdSelecionado == null
                          ? 'Primeiro selecione uma matéria'
                          : 'Selecione o tópico',
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('Nenhum tópico específico'),
                      ),
                      ...topicosDisponiveis.map(
                        (t) => DropdownMenuItem(
                          value: t['id']?.toString(),
                          child: Text(
                            t['nome'] ?? t['titulo'] ?? 'Tópico',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: materiaIdSelecionado == null
                        ? null
                        : (v) => setStateDialog(() => topicoIdSelecionado = v),
                  ),

                  const SizedBox(height: 16),
                  const Text(
                    'Descrição (opcional):',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: descricaoController,
                    decoration: const InputDecoration(
                      hintText: 'Ex: Resumo, Exercícios, Anotações...',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    maxLines: 2,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                onPressed: () async {
                  await RecursosService.adicionarRecurso(
                    nome: nomeArquivo,
                    tipo: tipo,
                    caminhoLocal: caminhoLocal,
                    origem: origem,
                    conteudoBase64: conteudoBase64,
                    mimeType: mimeType,
                    tamanhoBytes: tamanhoBytes,
                    pastaId: _pastaAtualId,
                    materiaIds: materiaIdSelecionado != null
                        ? [materiaIdSelecionado!]
                        : [],
                    topicoIds: topicoIdSelecionado != null
                        ? [topicoIdSelecionado!]
                        : [],
                    descricao: descricaoController.text.isEmpty
                        ? null
                        : descricaoController.text,
                  );
                  if (!context.mounted) return;
                  final messenger = ScaffoldMessenger.of(context);
                  Navigator.pop(context);
                  _carregarRecursos();
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        '✅ Recurso adicionado e vinculado com sucesso!',
                      ),
                      backgroundColor: context.cores.sucesso,
                    ),
                  );
                },
                child: const Text('Adicionar'),
              ),
            ],
          );
        },
      ),
    );
    // Cancelou ou fechou sem adicionar: devolve a permissão do documento
    // apontado, para o sistema não acumular acessos sem uso.
    await RecursosService.liberarSeNaoUsado(caminhoLocal);
  }

  void _mostrarDialogVincularMais(Map<String, dynamic> recurso) async {
    Map<String, ConteudoConcurso> concursosAgrupados = {};
    try {
      concursosAgrupados =
          await AgrupadorMateriasService.obterMateriasAgrupadas();
    } catch (e) {
      // Falha ao carregar a árvore de concursos/matérias: o diálogo segue
      // aberto, só fica sem essas opções de vínculo pré-carregadas.
      logErroTratado('TelaBiblioteca._mostrarDialogVincularMais', e);
    }

    String? concursoIdSelecionado;
    String? materiaIdSelecionado;

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateDialog) {
          List<MateriaDados> materiasDisponiveis = [];
          if (concursoIdSelecionado != null &&
              concursosAgrupados.containsKey(concursoIdSelecionado)) {
            materiasDisponiveis =
                concursosAgrupados[concursoIdSelecionado]!.materias;
          }

          return AlertDialog(
            title: Text('Vincular "${recurso['nome']}" a outra matéria'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Selecione o edital:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 8),
                DropdownButton<String?>(
                  value: concursoIdSelecionado,
                  isExpanded: true,
                  hint: const Text('Selecione o edital'),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Selecione'),
                    ),
                    ...concursosAgrupados.entries.map(
                      (entry) => DropdownMenuItem(
                        value: entry.value.concursoId,
                        child: Text(
                          '${entry.value.concursoNome} (${entry.value.banca})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    setStateDialog(() {
                      concursoIdSelecionado = v;
                      materiaIdSelecionado = null;
                    });
                  },
                ),
                const SizedBox(height: 16),
                const Text(
                  'Selecione a matéria:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 8),
                DropdownButton<String?>(
                  value: materiaIdSelecionado,
                  isExpanded: true,
                  hint: Text(
                    concursoIdSelecionado == null
                        ? 'Primeiro escolha o edital'
                        : 'Selecione a matéria',
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Selecione'),
                    ),
                    ...materiasDisponiveis.map(
                      (m) => DropdownMenuItem(
                        value: m.id,
                        child: Text(m.nome, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ],
                  onChanged: concursoIdSelecionado == null
                      ? null
                      : (v) => setStateDialog(() => materiaIdSelecionado = v),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                onPressed: materiaIdSelecionado == null
                    ? null
                    : () async {
                        await RecursosService.vincularRecursoA(
                          recurso['id'],
                          materiaId: materiaIdSelecionado,
                        );
                        if (!context.mounted) return;
                        final messenger = ScaffoldMessenger.of(context);
                        Navigator.pop(context);
                        _carregarDadosIniciais();
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              '✅ Novo vínculo adicionado com sucesso!',
                            ),
                            backgroundColor: context.cores.sucesso,
                          ),
                        );
                      },
                child: const Text('Vincular'),
              ),
            ],
          );
        },
      ),
    );
  }
}

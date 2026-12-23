import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';
import 'package:open_file/open_file.dart';
import 'package:url_launcher/url_launcher.dart';
import '../db/app_storage.dart';
import 'dart:convert';
import '../servicos/recursos_service.dart';
import '../servicos/agrupador_materias_service.dart';
import '../log_utils.dart';
import '../utils/web_blob_opener.dart' as web_blob;

/// Tipo MIME por extensão, usado só na versão web pra o navegador saber como
/// abrir o blob (PDF renderiza, vídeo toca, resto cai pra download).
String _mimeTypePorExtensao(String nomeArquivo) {
  final ext = nomeArquivo.toLowerCase().split('.').last;
  const mapa = {
    'pdf': 'application/pdf',
    'epub': 'application/epub+zip',
    'mp4': 'video/mp4',
    'mkv': 'video/x-matroska',
    'mov': 'video/quicktime',
    'webm': 'video/webm',
    'avi': 'video/x-msvideo',
    'm4v': 'video/x-m4v',
    'txt': 'text/plain',
    'md': 'text/markdown',
  };
  return mapa[ext] ?? 'application/octet-stream';
}

class TelaBiblioteca extends StatefulWidget {
  const TelaBiblioteca({super.key});

  @override
  State<TelaBiblioteca> createState() => _TelaBibliotecaState();
}

class _TelaBibliotecaState extends State<TelaBiblioteca>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _busca = TextEditingController();
  bool _carregando = true;
  List<Map<String, dynamic>> _recursos = [];
  Map<String, String> _nomesMateriasCache = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _carregarDadosIniciais();
  }

  Future<void> _carregarDadosIniciais() async {
    await _carregarNomesMaterias();
    await _carregarRecursos();
  }

  Future<void> _carregarNomesMaterias() async {
    try {
      final agrupadas = await AgrupadorMateriasService.obterMateriasAgrupadas();
      final mapa = <String, String>{};
      for (var conteudo in agrupadas.values) {
        for (var mat in conteudo.materias) {
          mapa[mat.id] = '${mat.nome} (${conteudo.concursoNome})';
        }
      }
      if (mounted) {
        setState(() {
          _nomesMateriasCache = mapa;
        });
      }
    } catch (e) {
      // Falha ao montar o cache de nomes (usado só para exibir "Matéria
      // (Edital)" nos filtros): não é crítico, a tela segue sem esse rótulo.
      logErroTratado('TelaBiblioteca._carregarNomesMaterias', e);
    }
  }

  Future<void> _carregarRecursos() async {
    setState(() => _carregando = true);
    try {
      String? tipo;
      if (_tabController.index == 1) tipo = 'pdf';
      if (_tabController.index == 2) tipo = 'epub';
      if (_tabController.index == 3) tipo = 'nota';
      if (_tabController.index == 4) tipo = 'video';

      final recursos = await RecursosService.listarRecursos(
        tipo: tipo,
        busca: _busca.text.isEmpty ? null : _busca.text,
      );
      if (mounted) {
        setState(() {
          _recursos = recursos;
          _carregando = false;
        });
      }
    } catch (e) {
      // Usuário já vê a mensagem de erro na SnackBar abaixo; loga também
      // para investigar falhas recorrentes ao listar recursos.
      logErroTratado('TelaBiblioteca._carregarRecursos', e);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erro ao carregar: $e')));
      }
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _importarArquivo(
    String tipo,
    String label,
    List<String> extensoes,
  ) async {
    try {
      final typeGroup = XTypeGroup(label: label, extensions: extensoes);
      final XFile? arquivo = await openFile(acceptedTypeGroups: [typeGroup]);

      if (arquivo == null || !mounted) return;

      if (kIsWeb) {
        // Na web não existe caminho de arquivo no disco: lê os bytes do
        // próprio seletor e guarda como base64 pra poder reabrir depois.
        final bytes = await arquivo.readAsBytes();
        _mostrarDialogAdicionarRecurso(
          nomeArquivo: arquivo.name,
          caminhoLocal: arquivo.name,
          tipo: tipo,
          conteudoBase64: base64Encode(bytes),
          mimeType: _mimeTypePorExtensao(arquivo.name),
        );
        return;
      }

      _mostrarDialogAdicionarRecurso(
        nomeArquivo: arquivo.name,
        caminhoLocal: arquivo.path,
        tipo: tipo,
      );
    } catch (e) {
      // Usuário já vê a mensagem de erro na SnackBar abaixo; loga também
      // para investigar falhas recorrentes do seletor de arquivos.
      logErroTratado('TelaBiblioteca._importarArquivo', e);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erro ao importar: $e')));
      }
    }
  }

  bool _ehLinkYoutubeValido(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return false;
    final host = uri.host.toLowerCase();
    return host == 'youtube.com' ||
        host.endsWith('.youtube.com') ||
        host == 'youtu.be' ||
        host.endsWith('.youtu.be');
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
                    const SnackBar(
                      content: Text(
                        '✅ Recurso adicionado e vinculado com sucesso!',
                      ),
                      backgroundColor: Colors.green,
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
                          const SnackBar(
                            content: Text(
                              '✅ Novo vínculo adicionado com sucesso!',
                            ),
                            backgroundColor: Colors.green,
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

  Future<void> _abrirRecurso(Map<String, dynamic> recurso) async {
    if (recurso['tipo'] == 'video' && recurso['origem'] == 'youtube') {
      final url = (recurso['caminhoLocal'] as String?) ?? '';
      final uri = Uri.tryParse(url);
      bool abriu = false;
      try {
        if (uri != null) {
          abriu = await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      } catch (e) {
        logErroTratado('TelaBiblioteca._abrirRecurso.youtube', e);
      }
      if (!abriu && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível abrir o vídeo no YouTube.'),
          ),
        );
      }
      return;
    }
    if (kIsWeb) {
      final tipoDoRecurso = (recurso['tipo'] ?? '').toString();
      final conteudoBase64 = recurso['conteudoBase64'] as String?;

      if (tipoDoRecurso == 'nota') {
        // Nota de texto: mostra o conteúdo direto num diálogo, sem precisar
        // de blob nem de nova aba.
        String texto;
        try {
          texto = conteudoBase64 != null
              ? utf8.decode(base64Decode(conteudoBase64))
              : '(sem conteúdo salvo)';
        } catch (e) {
          logErroTratado('TelaBiblioteca._abrirRecurso.nota', e);
          texto = '(não foi possível ler o conteúdo desta nota)';
        }
        if (mounted) {
          showDialog(
            context: context,
            builder: (context) => AlertDialog(
              title: Text(recurso['nome']?.toString() ?? 'Nota'),
              content: SingleChildScrollView(child: Text(texto)),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Fechar'),
                ),
              ],
            ),
          );
        }
        return;
      }

      if (conteudoBase64 == null || conteudoBase64.isEmpty) {
        // Recurso importado antes desta versão (sem bytes salvos): não tem
        // como reabrir, só orientar a reimportar.
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                '📚 Este arquivo foi adicionado antes do suporte a abrir '
                'arquivos na versão web. Remova e adicione de novo pra '
                'poder visualizá-lo aqui.',
              ),
            ),
          );
        }
        return;
      }

      try {
        final bytes = base64Decode(conteudoBase64);
        final mimeType =
            (recurso['mimeType'] as String?) ??
            _mimeTypePorExtensao(recurso['nome']?.toString() ?? '');
        final abriu = web_blob.abrirBytesComoBlob(
          bytes,
          mimeType,
          recurso['nome']?.toString() ?? 'arquivo',
        );
        if (!abriu && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                '⚠️ O navegador bloqueou a aba do arquivo. Permita pop-ups '
                'pra este site e tente de novo.',
              ),
            ),
          );
        }
      } catch (e) {
        logErroTratado('TelaBiblioteca._abrirRecurso.web', e);
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Não foi possível abrir: $e')));
        }
      }
      return;
    }
    try {
      final caminho = recurso['caminhoLocal'] as String?;
      if (caminho != null && caminho.isNotEmpty) {
        final arquivo = File(caminho);
        if (await arquivo.exists()) {
          final resultado = await OpenFile.open(caminho);
          if (resultado.type != ResultType.done && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Não foi possível abrir: ${resultado.message}'),
              ),
            );
          }
        } else if (mounted) {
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
      logErroTratado('TelaBiblioteca._abrirRecurso', e);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erro ao abrir: $e')));
      }
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _busca.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('📚 Minha Biblioteca'),
        bottom: TabBar(
          controller: _tabController,
          onTap: (_) => _carregarRecursos(),
          tabs: const [
            Tab(text: 'Todos', icon: Icon(Icons.all_inclusive)),
            Tab(text: 'PDFs', icon: Icon(Icons.picture_as_pdf)),
            Tab(text: 'EPUBs', icon: Icon(Icons.book)),
            Tab(text: 'Notas', icon: Icon(Icons.note)),
            Tab(text: 'Vídeos', icon: Icon(Icons.smart_display)),
          ],
        ),
      ),
      floatingActionButton: PopupMenuButton<String>(
        onSelected: (valor) {
          if (valor == 'pdf') _importarArquivo('pdf', 'PDFs', ['pdf']);
          if (valor == 'epub') {
            _importarArquivo('epub', 'Livros EPUB', ['epub']);
          }
          if (valor == 'nota') {
            _importarArquivo('nota', 'Documentos de Texto', ['txt', 'md']);
          }
          if (valor == 'video_youtube') _adicionarLinkYoutube();
          if (valor == 'video_arquivo') {
            _importarArquivo('video', 'Vídeos', [
              'mp4',
              'mkv',
              'mov',
              'webm',
              'avi',
              'm4v',
            ]);
          }
        },
        itemBuilder: (context) => [
          const PopupMenuItem(value: 'pdf', child: Text('Importar PDF')),
          const PopupMenuItem(value: 'epub', child: Text('Importar EPUB')),
          const PopupMenuItem(value: 'nota', child: Text('Importar Nota')),
          const PopupMenuDivider(),
          const PopupMenuItem(
            value: 'video_youtube',
            child: Text('📺 Vídeo do YouTube'),
          ),
          const PopupMenuItem(
            value: 'video_arquivo',
            child: Text('🎬 Vídeo do dispositivo'),
          ),
        ],
        child: FloatingActionButton(
          heroTag: null,
          onPressed: null,
          child: const Icon(Icons.add),
        ),
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: TextField(
                    controller: _busca,
                    onChanged: (_) => _carregarRecursos(),
                    decoration: InputDecoration(
                      hintText: 'Buscar recurso...',
                      prefixIcon: const Icon(Icons.search),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      isDense: true,
                    ),
                  ),
                ),
                Expanded(
                  child: _recursos.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.folder_open,
                                size: 64,
                                color: Colors.grey[300],
                              ),
                              const SizedBox(height: 16),
                              const Text('Nenhum recurso encontrado'),
                              const SizedBox(height: 8),
                              const Text(
                                'Toque em [+] para adicionar PDF, EPUB, '
                                'Vídeo (YouTube/dispositivo) ou Anotações',
                                style: TextStyle(
                                  color: Colors.grey,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(8).copyWith(bottom: 40),
                          itemCount: _recursos.length,
                          itemBuilder: (context, index) {
                            final recurso = _recursos[index];
                            final materiaIds = List<String>.from(
                              recurso['materiaIds'] ?? [],
                            );

                            return Card(
                              margin: const EdgeInsets.symmetric(
                                vertical: 4,
                                horizontal: 0,
                              ),
                              child: ListTile(
                                leading: Icon(
                                  recurso['tipo'] == 'video' &&
                                          recurso['origem'] == 'youtube'
                                      ? Icons.smart_display
                                      : RecursosService.obterIconeTipo(
                                          recurso['tipo'] ?? 'outro',
                                        ),
                                ),
                                title: Text(
                                  recurso['nome'] ?? 'Sem nome',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if ((recurso['descricao'] ?? '').isNotEmpty)
                                      Text(
                                        recurso['descricao'],
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                    const SizedBox(height: 2),
                                    Text(
                                      recurso['origem'] == 'youtube'
                                          ? '🔗 Link externo (YouTube)'
                                          : 'Tamanho: ${RecursosService.formatarTamanho(recurso['tamanhoBytes'] ?? 0)}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey[600],
                                      ),
                                    ),
                                    if (materiaIds.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Wrap(
                                        spacing: 4,
                                        runSpacing: 2,
                                        children: materiaIds.map((mId) {
                                          final nomeMat =
                                              _nomesMateriasCache[mId] ??
                                              'Matéria vinculada';
                                          return Chip(
                                            label: Text(
                                              nomeMat,
                                              style: const TextStyle(
                                                fontSize: 10,
                                              ),
                                            ),
                                            visualDensity:
                                                VisualDensity.compact,
                                            materialTapTargetSize:
                                                MaterialTapTargetSize
                                                    .shrinkWrap,
                                            padding: EdgeInsets.zero,
                                          );
                                        }).toList(),
                                      ),
                                    ],
                                  ],
                                ),
                                isThreeLine: true,
                                trailing: PopupMenuButton(
                                  itemBuilder: (context) => [
                                    const PopupMenuItem(
                                      value: 'abrir',
                                      child: Text('Abrir'),
                                    ),
                                    const PopupMenuItem(
                                      value: 'vincular_mais',
                                      child: Text('Vincular a outra matéria'),
                                    ),
                                    const PopupMenuItem(
                                      value: 'deletar',
                                      child: Text('Deletar'),
                                    ),
                                  ],
                                  onSelected: (value) async {
                                    if (value == 'abrir') {
                                      _abrirRecurso(recurso);
                                    } else if (value == 'vincular_mais') {
                                      _mostrarDialogVincularMais(recurso);
                                    } else if (value == 'deletar') {
                                      await RecursosService.deletarRecurso(
                                        recurso['id'],
                                      );
                                      _carregarRecursos();
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            '❌ Removido da biblioteca',
                                          ),
                                          backgroundColor: Colors.red,
                                        ),
                                      );
                                    }
                                  },
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}

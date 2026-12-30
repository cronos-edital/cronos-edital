import '../app_theme.dart';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';
import 'package:open_file/open_file.dart';
import 'package:url_launcher/url_launcher.dart';
import '../db/app_storage.dart';
import 'dart:convert';
import '../servicos/arvore_pastas.dart';
import '../servicos/duplicidade_recursos.dart';
import '../servicos/fonte_documentos.dart';
import '../servicos/pastas_biblioteca_service.dart';
import '../servicos/recursos_service.dart';
import '../sync/arquivos/sincronizador_arquivos.dart';
import '../sync/sync_service.dart';
import '../servicos/agrupador_materias_service.dart';
import '../log_utils.dart';
import '../utils/web_blob_opener.dart' as web_blob;
import '../desktop/componentes_desktop.dart';
import '../desktop/layout_desktop.dart';

part 'tela_biblioteca_desktop.dart';
part 'tela_biblioteca_dialogos.dart';
part 'tela_biblioteca_pastas.dart';
part 'tela_biblioteca_recursos.dart';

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

  /// Pasta aberta (`null` = raiz) e a árvore de todas as pastas.
  String? _pastaAtualId;
  ArvorePastas _arvore = ArvorePastas(const []);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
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
      if (_tabController.index == 5) tipo = 'link';

      final recursos = await RecursosService.listarRecursos(
        tipo: tipo,
        busca: _busca.text.isEmpty ? null : _busca.text,
      );
      final arvore = await PastasBibliotecaService.arvore();
      if (mounted) {
        setState(() {
          _recursos = recursos;
          _arvore = arvore;
          // A pasta aberta pode ter sido excluída (aqui ou em outro aparelho).
          if (_pastaAtualId != null && !arvore.existe(_pastaAtualId!)) {
            _pastaAtualId = null;
          }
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

  @override
  void dispose() {
    _tabController.dispose();
    _busca.dispose();
    super.dispose();
  }

  void _atualizar(VoidCallback mudanca) => setState(mudanca);

  Widget _menuAdicionar({required Widget child}) => PopupMenuButton<String>(
    onSelected: (valor) {
      if (valor == 'pdf') _importarArquivo('pdf', 'PDFs', ['pdf']);
      if (valor == 'epub') {
        _importarArquivo('epub', 'Livros EPUB', ['epub']);
      }
      if (valor == 'nota') {
        _importarArquivo('nota', 'Documentos de Texto', ['txt', 'md']);
      }
      if (valor == 'pasta') _novaPasta();
      if (valor == 'video_youtube') _adicionarLinkYoutube();
      if (valor == 'link') _adicionarLink();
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
      const PopupMenuItem(value: 'pasta', child: Text('📁 Nova pasta')),
      const PopupMenuDivider(),
      const PopupMenuItem(value: 'pdf', child: Text('Importar PDF')),
      const PopupMenuItem(value: 'epub', child: Text('Importar EPUB')),
      const PopupMenuItem(value: 'nota', child: Text('Importar Nota')),
      const PopupMenuDivider(),
      const PopupMenuItem(
        value: 'video_youtube',
        child: Text('📺 Vídeo do YouTube'),
      ),
      const PopupMenuItem(
        value: 'link',
        child: Text('🔗 Link (site, aula, material)'),
      ),
      const PopupMenuItem(
        value: 'video_arquivo',
        child: Text('🎬 Vídeo do dispositivo'),
      ),
    ],
    child: child,
  );

  Widget _campoBusca() => Padding(
    padding: const EdgeInsets.all(8),
    child: TextField(
      controller: _busca,
      onChanged: (_) => _carregarRecursos(),
      decoration: InputDecoration(
        hintText: 'Buscar recurso...',
        prefixIcon: const Icon(Icons.search),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        isDense: true,
      ),
    ),
  );

  Widget _semRecursos() => Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.folder_open, size: 64, color: Colors.grey[300]),
        const SizedBox(height: 16),
        const Text('Nenhum recurso encontrado'),
        const SizedBox(height: 8),
        Text(
          '${usarLayoutDesktop() ? 'Use "Adicionar" para incluir' : 'Toque em [+] para adicionar'} PDF, EPUB, '
          'Vídeo (YouTube/dispositivo), Link ou Anotações',
          style: const TextStyle(color: Colors.grey, fontSize: 12),
        ),
      ],
    ),
  );

  Widget _cartaoRecurso(BuildContext context, Map<String, dynamic> recurso) {
    final materiaIds = List<String>.from(recurso['materiaIds'] ?? []);

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 0),
      child: ListTile(
        leading: Icon(
          recurso['tipo'] == 'video' && recurso['origem'] == 'youtube'
              ? Icons.smart_display
              : RecursosService.obterIconeTipo(recurso['tipo'] ?? 'outro'),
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
                  : recurso['tipo'] == 'link'
                  ? '🔗 ${RecursosService.linkSeguro(recurso['caminhoLocal']?.toString())?.host ?? 'Link'}'
                  : 'Tamanho: ${RecursosService.formatarTamanho(recurso['tamanhoBytes'] ?? 0)}',
              style: TextStyle(fontSize: 11, color: Colors.grey[600]),
            ),
            if (_buscando && _pastaDe(recurso) != null)
              Text(
                '📁 ${_caminhoTexto(_pastaDe(recurso)!)}',
                style: TextStyle(fontSize: 11, color: Colors.grey[600]),
              ),
            if (materiaIds.isNotEmpty) ...[
              const SizedBox(height: 4),
              Wrap(
                spacing: 4,
                runSpacing: 2,
                children: materiaIds.map((mId) {
                  final nomeMat =
                      _nomesMateriasCache[mId] ?? 'Matéria vinculada';
                  return Chip(
                    label: Text(nomeMat, style: const TextStyle(fontSize: 10)),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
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
            const PopupMenuItem(value: 'abrir', child: Text('Abrir')),
            const PopupMenuItem(
              value: 'vincular_mais',
              child: Text('Vincular a outra matéria'),
            ),
            const PopupMenuItem(
              value: 'mover',
              child: Text('Mover para pasta'),
            ),
            if (FonteDocumentos.ehUri(recurso['caminhoLocal']?.toString()))
              const PopupMenuItem(
                value: 'reapontar',
                child: Text('Reapontar arquivo'),
              ),
            const PopupMenuItem(value: 'deletar', child: Text('Deletar')),
          ],
          onSelected: (value) async {
            if (value == 'abrir') {
              _abrirRecurso(recurso);
            } else if (value == 'vincular_mais') {
              _mostrarDialogVincularMais(recurso);
            } else if (value == 'mover') {
              _moverRecurso(recurso);
            } else if (value == 'reapontar') {
              _reapontarRecurso(recurso);
            } else if (value == 'deletar') {
              await RecursosService.deletarRecurso(recurso['id']);
              _carregarRecursos();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('❌ Removido da biblioteca'),
                  backgroundColor: context.cores.erro,
                ),
              );
            }
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (usarLayoutDesktop()) return _construirDesktop(context);

    return PopScope(
      // O botão voltar sobe uma pasta antes de sair da Biblioteca.
      canPop: _pastaAtualId == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _subirPasta();
      },
      child: Scaffold(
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
              Tab(text: 'Links', icon: Icon(Icons.language)),
            ],
          ),
        ),
        floatingActionButton: _menuAdicionar(
          child: const FloatingActionButton(
            heroTag: null,
            onPressed: null,
            child: Icon(Icons.add),
          ),
        ),
        body: _corpoPastas(context, grade: false),
      ),
    );
  }
}

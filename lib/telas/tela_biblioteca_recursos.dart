part of 'tela_biblioteca.dart';

enum _AcaoDuplicidade { abrir, vincular, adicionar, cancelar }

extension _BibliotecaRecursos on _TelaBibliotecaState {
  Future<void> _importarArquivo(
    String tipo,
    String label,
    List<String> extensoes,
  ) async {
    try {
      final fonte = RecursosService.fonteDocumentos;
      if (fonte != null) {
        // Android: aponta para o arquivo onde ele já está, sem copiar.
        await _importarApontado(fonte, tipo, extensoes);
        return;
      }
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

  /// Importa guardando só o endereço do documento (Android).
  Future<void> _importarApontado(
    FonteDocumentos fonte,
    String tipo,
    List<String> extensoes,
  ) async {
    final List<DocumentoApontado> docs;
    try {
      docs = await fonte.escolher(extensoes: extensoes);
    } on ErroDocumentos catch (e) {
      _avisar(e.mensagem);
      return;
    }
    if (docs.isEmpty || !mounted) return;
    final doc = docs.first;

    final dup = await RecursosService.duplicidadeDe(doc);
    if (dup != null) {
      final acao = await _perguntarDuplicidade(dup);
      if (acao != _AcaoDuplicidade.adicionar) {
        // A permissão pode ter sido renovada para um endereço já em uso:
        // só é devolvida se nenhum item o usa.
        await RecursosService.liberarSeNaoUsado(doc.uri);
      }
      if (!mounted) return;
      switch (acao) {
        case _AcaoDuplicidade.abrir:
          await _abrirRecurso(dup.recurso);
          return;
        case _AcaoDuplicidade.vincular:
          _mostrarDialogVincularMais(dup.recurso);
          return;
        case _AcaoDuplicidade.cancelar:
          return;
        case _AcaoDuplicidade.adicionar:
          break;
      }
    }

    _mostrarDialogAdicionarRecurso(
      nomeArquivo: doc.nome,
      caminhoLocal: doc.uri,
      tipo: tipo,
      tamanhoBytes: doc.tamanho,
    );
  }

  Future<_AcaoDuplicidade> _perguntarDuplicidade(Duplicidade dup) async {
    final nome = (dup.recurso['nome'] ?? 'arquivo').toString();
    final r = await showDialog<_AcaoDuplicidade>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          dup.exata
              ? 'Este arquivo já está na Biblioteca'
              : 'Parece o mesmo arquivo',
        ),
        content: Text(
          dup.exata
              ? '“$nome” já aponta para este arquivo. Não vou criar outro item.'
              : 'Já existe “$nome”, com o mesmo nome e tamanho. Quer usar o '
                    'item existente ou adicionar mesmo assim?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, _AcaoDuplicidade.cancelar),
            child: const Text('Cancelar'),
          ),
          if (!dup.exata)
            TextButton(
              onPressed: () => Navigator.pop(ctx, _AcaoDuplicidade.adicionar),
              child: const Text('Adicionar mesmo assim'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, _AcaoDuplicidade.vincular),
            child: Text(
              dup.exata ? 'Vincular o existente' : 'Usar o existente',
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, _AcaoDuplicidade.abrir),
            child: const Text('Abrir o existente'),
          ),
        ],
      ),
    );
    return r ?? _AcaoDuplicidade.cancelar;
  }

  static const _extensoesPorTipo = {
    'pdf': ['pdf'],
    'epub': ['epub'],
    'nota': ['txt', 'md'],
    'video': ['mp4', 'mkv', 'mov', 'webm', 'avi', 'm4v'],
  };

  /// Troca o arquivo para o qual o item aponta, mantendo vínculos e pasta.
  Future<void> _reapontarRecurso(Map<String, dynamic> recurso) async {
    final fonte = RecursosService.fonteDocumentos;
    if (fonte == null) return;
    try {
      final docs = await fonte.escolher(
        extensoes: _extensoesPorTipo[recurso['tipo']] ?? const [],
      );
      if (docs.isEmpty) return;
      await RecursosService.reapontar(recurso['id'].toString(), docs.first);
      _avisar('Arquivo reapontado.');
      await _carregarRecursos();
    } on ErroDocumentos catch (e) {
      _avisar(e.mensagem);
    }
  }

  /// Abre um item que aponta para um documento do aparelho. Devolve `true`
  /// se tratou o item (abriu ou avisou); `false` para seguir o caminho comum
  /// (por exemplo, baixar da nuvem).
  Future<bool> _abrirApontado(Map<String, dynamic> recurso) async {
    final fonte = RecursosService.fonteDocumentos;
    final uri = recurso['caminhoLocal']?.toString();
    if (fonte == null || !FonteDocumentos.ehUri(uri)) return false;
    final meta = await fonte.metadados(uri!);
    if (meta == null) return false;
    final abriu = await fonte.abrir(
      uri,
      mime: meta.mime ?? _mimeTypePorExtensao(meta.nome),
    );
    if (!abriu) _avisar('Nenhum aplicativo para abrir este tipo de arquivo.');
    return true;
  }

  void _avisarNaoEncontrado(Map<String, dynamic> recurso) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text(
          'Arquivo não encontrado ou sem permissão. Ele pode ter sido movido '
          'ou apagado.',
        ),
        action: SnackBarAction(
          label: 'Reapontar',
          onPressed: () => _reapontarRecurso(recurso),
        ),
      ),
    );
  }

  Future<void> _abrirRecurso(Map<String, dynamic> recurso) async {
    if (recurso['tipo'] == 'link' ||
        (recurso['tipo'] == 'video' && recurso['origem'] == 'youtube')) {
      // O endereço pode ter vindo de outro aparelho: só abre http/https.
      final uri = RecursosService.linkSeguro(
        recurso['caminhoLocal']?.toString(),
      );
      bool abriu = false;
      try {
        if (uri != null) {
          abriu = await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      } catch (e) {
        logErroTratado('TelaBiblioteca._abrirRecurso.link', e);
      }
      if (!abriu && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível abrir o link.')),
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
      final mensagem = ScaffoldMessenger.of(context);
      if (await _abrirApontado(recurso)) return;
      final File arquivo;
      try {
        arquivo = await SyncService.instancia.arquivoParaAbrir(recurso);
      } on ArquivoIndisponivel catch (e) {
        if (!mounted) return;
        if (FonteDocumentos.ehUri(recurso['caminhoLocal']?.toString())) {
          _avisarNaoEncontrado(recurso);
        } else {
          mensagem.showSnackBar(SnackBar(content: Text(e.motivo)));
        }
        return;
      }
      final resultado = await OpenFile.open(arquivo.path);
      if (resultado.type != ResultType.done && mounted) {
        mensagem.showSnackBar(
          SnackBar(
            content: Text('Não foi possível abrir: ${resultado.message}'),
          ),
        );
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
}

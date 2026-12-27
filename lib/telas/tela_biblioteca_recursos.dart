part of 'tela_biblioteca.dart';

extension _BibliotecaRecursos on _TelaBibliotecaState {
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
}

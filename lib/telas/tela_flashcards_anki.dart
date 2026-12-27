part of 'tela_flashcards.dart';

extension _FlashcardsAnkiDroid on _TelaFlashcardsMobileState {
  /// Envia pendentes ao AnkiDroid sem travar a tela.
  Future<void> _sincronizarAnki() async {
    if (!_decks.any(AnkiDroidSyncService.deckNoAnkiDroid)) return;
    try {
      final s = await _servicoAnki();
      final r = await s.sincronizar();
      if (r.enviados > 0 || r.vinculados > 0) await _carregar();
    } catch (e) {
      logErroTratado('TelaFlashcardsMobile._sincronizarAnki', e);
    }
  }

  Future<void> _moverParaAnkiDroid(_DeckNode node) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Estudar no AnkiDroid'),
        content: Text(
          'Os cards de "${node.nome}"${node.filhos.isEmpty ? '' : ' e dos sub-baralhos'} '
          'serão enviados ao AnkiDroid, que passa a agendar as revisões.\n\n'
          'Cards novos neste baralho (inclusive do caderno de erros) também vão '
          'para lá. Você pode revisar pelo AnkiDroid ou por aqui.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Enviar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(content: Text('Enviando ao AnkiDroid…')),
    );
    String msg;
    try {
      final r = await (await _servicoAnki()).moverParaAnkiDroid(node.id);
      msg = r.resumo;
    } on AnkiDroidException catch (e) {
      msg = e.codigo == 'not_installed'
          ? 'Instale o AnkiDroid neste aparelho para usar a integração.'
          : e.semPermissao
          ? 'Sem permissão para acessar o AnkiDroid. Autorize o Cronos Edital '
                'e confira, no AnkiDroid, Configurações › Avançado › '
                '"Habilitar acesso de outros apps" (AnkiDroid API).'
          : 'O AnkiDroid não respondeu: ${e.mensagem}';
    }
    await _carregar();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(msg), duration: const Duration(seconds: 6)),
      );
  }

  Future<void> _voltarParaApp(_DeckNode node) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Voltar a estudar no app'),
        content: const Text(
          'Os cards voltam ao agendamento que tinham no Cronos Edital antes de '
          'ir para o AnkiDroid. O progresso feito no AnkiDroid não é trazido '
          '(o AnkiDroid não compartilha o histórico com outros apps).\n\n'
          'Nada é apagado no AnkiDroid.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Voltar ao app'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await (await _servicoAnki()).voltarParaApp(node.id);
    await _carregar();
  }

  Future<void> _revisarNoAnkiDroid(_DeckNode node) async {
    final id = node.ankiDeckId;
    if (id == null) {
      await _sincronizarAnki();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Baralho ainda não chegou ao AnkiDroid.'),
          ),
        );
      }
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            TelaRevisaoAnkiDroid(ankiDeckId: id, nomeBaralho: node.nome),
      ),
    );
    await _atualizarAnki();
  }
}

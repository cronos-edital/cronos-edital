part of 'tela_flashcards.dart';

extension _FlashcardsImportacao on _TelaFlashcardsMobileState {
  Future<void> _abrirMenuImportacao() async {
    final opcao = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.data_object),
              title: const Text('Importar JSON'),
              subtitle: const Text('Lista de cards ou baralhos com cards'),
              onTap: () => Navigator.pop(context, 'json'),
            ),
            ListTile(
              leading: const Icon(Icons.table_rows_outlined),
              title: const Text('Importar CSV'),
              subtitle: const Text('Duas colunas: frente, verso'),
              onTap: () => Navigator.pop(context, 'csv'),
            ),
            ListTile(
              leading: const Icon(Icons.school_outlined),
              title: const Text('Importar do Anki (.apkg, .colpkg ou .zip)'),
              subtitle: const Text(
                'Exportado pelo Anki Desktop/AnkiDroid — se .apkg não aparecer no seletor, renomeie para .zip',
              ),
              onTap: () => Navigator.pop(context, 'apkg'),
            ),
            if (_ankiStatus.suportado)
              ListTile(
                leading: const Icon(Icons.phone_android),
                title: const Text('Importar do AnkiDroid'),
                subtitle: const Text(
                  'Direto do AnkiDroid instalado: escolha um baralho (texto, tags e agendamento; sem imagens/áudio)',
                ),
                onTap: () => Navigator.pop(context, 'ankidroid'),
              ),
          ],
        ),
      ),
    );
    if (opcao == 'json') await _importarArquivo(tipo: 'json');
    if (opcao == 'csv') await _importarArquivo(tipo: 'csv');
    if (opcao == 'apkg') await _importarApkg();
    if (opcao == 'ankidroid') await _importarDoAnkiDroid();
  }

  Future<void> _importarArquivo({required String tipo}) async {
    try {
      final XTypeGroup typeGroup = XTypeGroup(
        label: 'Arquivos $tipo',
        extensions: [tipo],
      );

      final XFile? arquivo = await openFile(acceptedTypeGroups: [typeGroup]);
      if (arquivo == null) return;

      final texto = await arquivo.readAsString();

      final Map<String, List<Map<String, String>>> porBaralho = tipo == 'json'
          ? _interpretarJSON(texto)
          : _interpretarCSV(texto);

      final totalCards = porBaralho.values.fold<int>(
        0,
        (acc, l) => acc + l.length,
      );
      if (totalCards == 0) {
        _mostrarErro('Nenhum card encontrado nesse arquivo.');
        return;
      }

      if (!mounted) return;
      final confirmar = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Confirmar importação'),
          content: Text(
            '${porBaralho.length} baralho(s), $totalCards card(s) encontrados em "${arquivo.name}".\n\n'
            'Serão criados como novos baralhos/cards neste concurso, com as mesmas métricas de repetição espaçada do desktop.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Importar'),
            ),
          ],
        ),
      );
      if (confirmar != true) return;

      await _salvarImportacao(porBaralho);
      await _carregar(sincronizarAnki: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$totalCards card(s) importado(s) com sucesso!'),
          ),
        );
      }
    } catch (e) {
      // Usuário já vê a mensagem de erro via `_mostrarErro`; loga também
      // para investigar falhas recorrentes na importação JSON/CSV.
      logErroTratado('TelaFlashcardsMobile._importar', e);
      _mostrarErro('Erro ao importar: $e');
    }
  }

  /// Exporta o baralho (com subbaralhos, agendamento, histórico e mídia)
  /// num .apkg que o Anki desktop, AnkiDroid e AnkiMobile importam.
  Future<void> _exportarApkg(_DeckNode node) async {
    final ids = <String>{};
    void coletar(_DeckNode n) {
      ids.add(n.id);
      n.filhos.forEach(coletar);
    }

    coletar(node);
    final cards = _cards
        .where((c) => ids.contains(c['deckId']?.toString()))
        .toList();
    if (cards.isEmpty) {
      _mostrarErro('Esse baralho não tem cards para exportar.');
      return;
    }
    try {
      final prefs = await AppStorage.getInstance();
      final idsCards = {for (final c in cards) c['id']?.toString()};
      final log = (await _lerLista(
        prefs,
        'ct_flashcard_log',
      )).where((l) => idsCards.contains(l['cardId']?.toString())).toList();
      final bytes = await ExportadorAnki().exportar(
        decks: _decks,
        cards: cards,
        log: log,
        nomeConcurso: (widget.concurso['nome'] ?? 'Concurso').toString(),
      );
      final nome =
          '${node.nome.replaceAll(RegExp(r'[^\w\-À-ÿ ]'), '').trim().replaceAll(' ', '_')}.apkg';
      final ok = await entregarBytesGerados(
        nome: nome.length > 5 ? nome : 'cronos_edital.apkg',
        bytes: bytes,
        mimeType: 'application/apkg',
        assunto: 'Baralho ${node.nome} (Cronos Edital)',
      );
      if (ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${cards.length} card(s) exportado(s) para o Anki.'),
          ),
        );
      }
    } catch (e) {
      logErroTratado('TelaFlashcardsMobile._exportarApkg', e);
      _mostrarErro('Não foi possível exportar o baralho: $e');
    }
  }

  /// Importa um baralho direto do AnkiDroid instalado (API de conteúdo).
  Future<void> _importarDoAnkiDroid() async {
    final servico = await _servicoAnki();
    final gw = servico.gateway;
    try {
      var st = await gw.status();
      if (!st.instalado) {
        _mostrarErro('Instale o AnkiDroid neste aparelho para importar dele.');
        return;
      }
      if (!st.permissao && !await gw.pedirPermissao()) {
        _mostrarErro(
          'Sem permissão para ler o AnkiDroid. Autorize o Cronos Edital e '
          'confira, no AnkiDroid, Configurações › Avançado › "Habilitar '
          'acesso de outros apps" (AnkiDroid API).',
        );
        return;
      }
      final baralhos = baralhosImportaveis([
        for (final (id, nome) in await gw.listarBaralhos())
          BaralhoAnkiDroid(id, nome),
      ]);
      if (!mounted) return;
      if (baralhos.isEmpty) {
        _mostrarErro('Nenhum baralho encontrado no AnkiDroid.');
        return;
      }
      final escolhido = await showDialog<BaralhoAnkiDroid>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Baralho do AnkiDroid'),
          children: [
            for (final b in baralhos)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, b),
                child: Padding(
                  padding: EdgeInsets.only(left: 16.0 * b.nivel),
                  child: Text(b.caminho.last),
                ),
              ),
          ],
        ),
      );
      if (escolhido == null || !mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const AlertDialog(
          content: Row(
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 16),
              Expanded(child: Text('Lendo o baralho no AnkiDroid...')),
            ],
          ),
        ),
      );
      ImportacaoAnki resultado;
      final importador = ImportadorAnki(
        storage: await AppStorage.getInstance(),
      );
      try {
        final raw = await gw.lerBaralho(escolhido.id);
        resultado = importador.prepararColecao(
          colecaoDoAnkiDroid(raw),
          concursoId: widget.concurso['id'].toString(),
          nomePadrao: escolhido.caminho.last,
        );
      } finally {
        if (mounted) Navigator.of(context).pop();
      }
      if (resultado.cardsNovos.isEmpty) {
        _mostrarErro(
          resultado.duplicados > 0
              ? 'Todos os ${resultado.duplicados} card(s) desse baralho já foram importados.'
              : 'Nenhum card com conteúdo foi encontrado nesse baralho.',
        );
        return;
      }
      if (!mounted) return;
      final confirmar = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Importar do AnkiDroid'),
          content: SingleChildScrollView(
            child: Text(resumoImportacaoAnki(resultado, escolhido.nome)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Importar'),
            ),
          ],
        ),
      );
      if (confirmar != true) return;
      await importador.gravar(resultado);
      await _carregar();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${resultado.cardsNovos.length} card(s) importado(s) do AnkiDroid.',
            ),
          ),
        );
      }
    } on AnkiDroidException catch (e) {
      logErroTratado('TelaFlashcardsMobile._importarDoAnkiDroid', e);
      _mostrarErro(
        e.semPermissao
            ? 'O AnkiDroid negou o acesso. Ative "Habilitar acesso de outros apps" nas configurações avançadas dele.'
            : 'O AnkiDroid não respondeu: ${e.mensagem}',
      );
    } catch (e) {
      logErroTratado('TelaFlashcardsMobile._importarDoAnkiDroid', e);
      _mostrarErro('Erro ao importar do AnkiDroid: $e');
    }
  }

  Future<void> _importarApkg() async {
    var dialogAberto = false;
    void fecharDialogo() {
      if (mounted && dialogAberto && Navigator.canPop(context)) {
        Navigator.pop(context);
      }
      dialogAberto = false;
    }

    try {
      // file_picker devolve um handle (Android: caminho; web: blob) e só lê
      // os bytes depois da checagem de tamanho — evita OOM com pacotes grandes.
      final arquivo = await FilePicker.pickFile();
      if (arquivo == null) return;
      final tamanho = await arquivo.length();
      if (tamanho != null && tamanho > LimitesApkg.tamanhoMaximoArquivo) {
        _mostrarErro('O arquivo do Anki excede o limite de 300 MB.');
        return;
      }
      if (mounted) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => const AlertDialog(
            content: Row(
              children: [
                CircularProgressIndicator(),
                SizedBox(width: 16),
                Expanded(child: Text('Lendo o pacote do Anki...')),
              ],
            ),
          ),
        );
        dialogAberto = true;
      }
      final storage = await AppStorage.getInstance();
      final importador = ImportadorAnki(storage: storage);
      ImportacaoAnki resultado;
      try {
        final bytes = await arquivo.readAsBytes();
        resultado = await importador.preparar(
          bytes,
          concursoId: widget.concurso['id'].toString(),
          nomeArquivo: arquivo.name,
        );
      } finally {
        fecharDialogo();
      }

      if (resultado.cardsNovos.isEmpty) {
        _mostrarErro(
          resultado.duplicados > 0
              ? 'Todos os ${resultado.duplicados} card(s) deste pacote já foram importados.'
              : 'Nenhum card com conteúdo foi encontrado nesse pacote.',
        );
        return;
      }
      if (!mounted) return;
      final confirmar = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Importar do Anki'),
          content: SingleChildScrollView(
            child: Text(resumoImportacaoAnki(resultado, arquivo.name)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Importar'),
            ),
          ],
        ),
      );
      if (confirmar != true) return;
      await importador.gravar(resultado);
      await _carregar(sincronizarAnki: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${resultado.cardsNovos.length} card(s) importado(s) do Anki.',
            ),
          ),
        );
      }
    } catch (e) {
      logErroTratado('TelaFlashcardsMobile._importarApkg', e);
      fecharDialogo();
      _mostrarErro(
        e is FormatException ? e.message : 'Erro ao importar do Anki: $e',
      );
    }
  }

  Map<String, List<Map<String, String>>> _interpretarJSON(String texto) {
    final resultado = <String, List<Map<String, String>>>{};

    String? frenteDe(Map m) =>
        (m['front'] ?? m['frente'] ?? m['pergunta'] ?? m['question'])
            ?.toString();
    String? versoDe(Map m) =>
        (m['back'] ?? m['verso'] ?? m['resposta'] ?? m['answer'])?.toString();

    void adicionar(String baralho, dynamic item) {
      if (item is! Map) return;
      final frente = frenteDe(item);
      final verso = versoDe(item);
      if (frente == null || frente.trim().isEmpty) return;
      resultado.putIfAbsent(baralho, () => []).add({
        'front': frente.trim(),
        'back': (verso ?? '').trim(),
      });
    }

    final decodificado = jsonDecode(texto);

    if (decodificado is List) {
      for (final item in decodificado) {
        adicionar('Importado', item);
      }
    } else if (decodificado is Map) {
      if (decodificado['baralhos'] is List) {
        for (final baralho in decodificado['baralhos'] as List) {
          if (baralho is! Map) continue;
          final nome = (baralho['nome'] ?? baralho['name'] ?? 'Importado')
              .toString();
          final cardsList = baralho['cards'] ?? baralho['flashcards'] ?? [];
          if (cardsList is List) {
            for (final item in cardsList) {
              adicionar(nome, item);
            }
          }
        }
      } else if (decodificado['cards'] is List ||
          decodificado['flashcards'] is List) {
        final lista =
            (decodificado['cards'] ?? decodificado['flashcards']) as List;
        final nome =
            (decodificado['nome'] ?? decodificado['name'] ?? 'Importado')
                .toString();
        for (final item in lista) {
          adicionar(nome, item);
        }
      } else {
        for (final entry in decodificado.entries) {
          if (entry.value is List) {
            for (final item in entry.value as List) {
              adicionar(entry.key.toString(), item);
            }
          }
        }
      }
    }

    return resultado;
  }

  Map<String, List<Map<String, String>>> _interpretarCSV(String texto) {
    final linhas = texto
        .split(RegExp(r'\r\n|\r|\n'))
        .where((l) => l.trim().isNotEmpty)
        .toList();
    final cards = <Map<String, String>>[];

    List<String> dividirLinha(String linha) {
      final separador = linha.contains(';') && !linha.contains(',') ? ';' : ',';
      final regex = RegExp('(?:^|$separador)("(?:[^"]|"")*"|[^$separador]*)');
      final campos = <String>[];
      for (final m in regex.allMatches(linha)) {
        var valor = m.group(1) ?? '';
        if (valor.startsWith('"') && valor.endsWith('"') && valor.length >= 2) {
          valor = valor.substring(1, valor.length - 1).replaceAll('""', '"');
        }
        campos.add(valor);
      }
      return campos;
    }

    for (int i = 0; i < linhas.length; i++) {
      final campos = dividirLinha(linhas[i]);
      if (campos.length < 2) continue;
      final frente = campos[0].trim();
      final verso = campos[1].trim();
      if (i == 0) {
        final frenteLower = frente.toLowerCase();
        final possiveisCabecalhos = ['frente', 'front', 'pergunta', 'question'];
        if (possiveisCabecalhos.contains(frenteLower)) continue;
      }
      if (frente.isEmpty) continue;
      cards.add({'front': frente, 'back': verso});
    }

    return cards.isEmpty ? {} : {'Importado': cards};
  }

  Future<void> _salvarImportacao(
    Map<String, List<Map<String, String>>> porBaralho, {
    Map<String, List<RevisaoAnki>> revlogAnki = const {},
  }) async {
    final prefs = await AppStorage.getInstance();
    final idConcurso = widget.concurso['id'].toString();

    Future<List<dynamic>> ler(String chave) async {
      final json = prefs.getString(chave);
      if (json == null || json.isEmpty) return [];
      try {
        final decoded = jsonDecode(json);
        return decoded is List ? decoded : [];
      } catch (e) {
        // Coleção salva em formato antigo/corrompido: trata como vazia — a
        // importação segue em frente criando os decks/cards do zero.
        logErroTratado('TelaFlashcardsMobile._salvarImportacao.ler', e);
        return [];
      }
    }

    final decksAtuais = await ler('ct_flashcard_decks');
    final cardsAtuais = await ler('ct_flashcards');
    final logImportado = <Map<String, dynamic>>[];

    int contadorDeck = 0;
    int contadorCard = 0;
    final agora = DateTime.now();

    for (final entry in porBaralho.entries) {
      contadorDeck += 1;
      final deckId = 'deck_${agora.microsecondsSinceEpoch}_$contadorDeck';
      decksAtuais.add({
        'id': deckId,
        'concursoId': idConcurso,
        'nome': entry.key,
        'parentId': null,
        'order': decksAtuais.length,
      });

      for (final card in entry.value) {
        contadorCard += 1;
        final novo = <String, dynamic>{
          'id': 'card_${agora.microsecondsSinceEpoch}_$contadorCard',
          'concursoId': idConcurso,
          'deckId': deckId,
          'type': 'flip',
          'front': card['front'],
          'back': card['back'],
          'createdAt': agora.toIso8601String(),
          'srs': srs.initSrs(),
        };
        final historico = revlogAnki[card['ankiCid']];
        if (historico != null && historico.isNotEmpty) {
          final aplicado = aplicarHistoricoImportado(
            card: novo,
            historico: [
              for (final h in historico) (rating: h.rating, quando: h.quando),
            ],
            config: SrsConfig.atual.value,
            concursoId: idConcurso,
          );
          novo['srs'] = aplicado.srs;
          logImportado.addAll(aplicado.log);
        }
        cardsAtuais.add(novo);
      }
    }

    final decksAnteriores = prefs.getString('ct_flashcard_decks');
    final cardsAnteriores = prefs.getString('ct_flashcards');
    try {
      await prefs.setString('ct_flashcard_decks', jsonEncode(decksAtuais));
      await prefs.setString('ct_flashcards', jsonEncode(cardsAtuais));
      if (logImportado.isNotEmpty) {
        final logAtual = await ler('ct_flashcard_log');
        await prefs.setString(
          'ct_flashcard_log',
          jsonEncode([...logAtual, ...logImportado]),
        );
      }
    } catch (e) {
      // Se a segunda gravação falhar, restaura o primeiro JSON para não
      // deixar decks e cards em estados diferentes.
      try {
        if (decksAnteriores == null) {
          await prefs.remove('ct_flashcard_decks');
        } else {
          await prefs.setString('ct_flashcard_decks', decksAnteriores);
        }
        if (cardsAnteriores == null) {
          await prefs.remove('ct_flashcards');
        } else {
          await prefs.setString('ct_flashcards', cardsAnteriores);
        }
      } catch (rollbackError) {
        logErroTratado(
          'TelaFlashcardsMobile._salvarImportacao.rollback',
          rollbackError,
        );
      }
      rethrow;
    }
  }
}

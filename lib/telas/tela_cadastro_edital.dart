import '../app_theme.dart';
import '../agenda/agenda_service.dart';
import '../agenda/evento_concurso.dart';
import 'dart:convert';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../db/app_storage.dart';
import '../log_utils.dart';
import '../servicos/busca_online_edital.dart';
import '../servicos/cabecalho_edital_json.dart';
import '../servicos/prompt_extracao_edital.dart';
import '../desktop/componentes_desktop.dart';
import '../desktop/layout_desktop.dart';

part 'tela_cadastro_edital_desktop.dart';

class TelaCadastroEdital extends StatefulWidget {
  // Quando fornecido, a tela entra em modo EDIÇÃO: os campos vêm
  // preenchidos com os dados desse concurso e, ao salvar, atualiza o
  // registro existente em vez de criar um novo.
  final Map<String, dynamic>? concursoExistente;

  const TelaCadastroEdital({super.key, this.concursoExistente});

  bool get _emEdicao => concursoExistente != null;

  @override
  State<TelaCadastroEdital> createState() => _TelaCadastroEditalState();
}

// Estrutura temporária de matéria->tópico->subtópico enquanto o usuário
// revisa o que foi importado, antes de salvar de fato.
class _MateriaTemp {
  String nome;
  final List<_TopicoTemp> topicos;
  _MateriaTemp(this.nome, this.topicos);
}

class _TopicoTemp {
  String nome;
  final List<String> subtopicos;
  _TopicoTemp(this.nome, this.subtopicos);
}

/// Como o usuário quer cadastrar um edital novo.
enum _ModoCadastro { importar, digitar }

/// Etapas possíveis do cadastro (a lista muda conforme o modo escolhido).
enum _Passo { modo, importar, gerais, data, resumo }

class _TelaCadastroEditalState extends State<TelaCadastroEdital> {
  int _passoAtual = 0;

  /// Só vale para edital novo; `null` até o usuário escolher.
  _ModoCadastro? _modo;

  /// Importar JSON ou digitar: edital novo importa só se escolheu importar;
  /// edição sempre mostra o bloco de matérias (opcional).
  bool get _mostraImportacao =>
      widget._emEdicao || _modo == _ModoCadastro.importar;

  List<_Passo> get _passos => widget._emEdicao
      ? const [_Passo.gerais, _Passo.data, _Passo.importar, _Passo.resumo]
      : [
          _Passo.modo,
          if (_modo == _ModoCadastro.importar) _Passo.importar,
          _Passo.gerais,
          _Passo.data,
          _Passo.resumo,
        ];

  int get _ultimoPasso => _passos.length - 1;

  void _escolherModo(_ModoCadastro modo) {
    setState(() {
      _modo = modo;
      if (modo == _ModoCadastro.digitar) {
        // Quem escolhe digitar não leva junto nada que tenha sido importado.
        _jsonController.clear();
        _materiasImportadas = [];
        _eventosJson = null;
        _nomeArquivoImportado = null;
        _erroImportacao = null;
      }
      // No celular avança para a etapa seguinte; no computador o formulário
      // é uma página só e o passo atual não é usado.
      if (!usarLayoutDesktop()) _passoAtual = 1;
    });
  }

  Widget _camposModo() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'Como você quer cadastrar?',
        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
      ),
      const SizedBox(height: 12),
      _cartaoModo(
        icone: Icons.upload_file,
        titulo: 'Importar de um arquivo JSON',
        descricao:
            'Preenche nome, banca, cargo, salário, matérias e tópicos de uma vez.',
        selecionado: _modo == _ModoCadastro.importar,
        aoTocar: () => _escolherModo(_ModoCadastro.importar),
      ),
      const SizedBox(height: 10),
      _cartaoModo(
        icone: Icons.edit_outlined,
        titulo: 'Digitar manualmente',
        descricao: 'Você preenche os dados e adiciona as matérias depois.',
        selecionado: _modo == _ModoCadastro.digitar,
        aoTocar: () => _escolherModo(_ModoCadastro.digitar),
      ),
    ],
  );

  Widget _cartaoModo({
    required IconData icone,
    required String titulo,
    required String descricao,
    required bool selecionado,
    required VoidCallback aoTocar,
  }) => Card(
    margin: EdgeInsets.zero,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(
        color: selecionado ? context.cores.marca : Colors.grey.shade400,
        width: selecionado ? 2 : 1,
      ),
    ),
    child: ListTile(
      leading: Icon(icone, color: context.cores.marca),
      title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(descricao),
      trailing: selecionado ? const Icon(Icons.check_circle) : null,
      onTap: aoTocar,
    ),
  );
  bool _isPreEdital = false;
  DateTime? _dataProva;

  /// Campo opcional `eventos` do JSON de edital (issue #62).
  Object? _eventosJson;

  /// Explica ao usuário o modo escolhido automaticamente pelas datas do JSON.
  String? _avisoModoAuto;
  bool _salvando = false;
  String? _erroImportacao;
  String? _nomeArquivoImportado;

  final _nomeController = TextEditingController();
  final _cargoController = TextEditingController();
  final _bancaController = TextEditingController();
  final _salarioController = TextEditingController();
  String? _logoBase64;
  bool _buscando = false;
  final _busca = BuscaOnlineEdital();
  final _jsonController = TextEditingController();

  List<_MateriaTemp> _materiasImportadas = [];

  /// Matérias que o edital já tem (só na edição), para o usuário ver que elas
  /// continuam lá e que importar apenas ACRESCENTA novas.
  List<String> _materiasExistentes = [];

  @override
  void initState() {
    super.initState();
    final existente = widget.concursoExistente;
    if (existente != null) {
      _nomeController.text = (existente['nome'] ?? existente['titulo'] ?? '')
          .toString();
      _cargoController.text = (existente['cargo'] ?? '').toString();
      _bancaController.text =
          (existente['banca'] ?? existente['instituicao'] ?? '').toString();
      _salarioController.text = (existente['salario'] ?? '').toString();
      _logoBase64 = existente['logoBase64']?.toString();
      _isPreEdital = existente['preEdital'] == true;

      String? dataStr = existente['data_prova'] ?? existente['dataProva'];
      if (dataStr != null && dataStr.isNotEmpty) {
        _dataProva = DateTime.tryParse(dataStr);
      }
      _carregarMateriasExistentes(existente['id']?.toString());
    }
  }

  Future<void> _carregarMateriasExistentes(String? concursoId) async {
    if (concursoId == null) return;
    final prefs = await AppStorage.getInstance();
    final materias = _decodificarLista(
      prefs.getString('ct_materias'),
    ).where((m) => (m['concursoId'] ?? '').toString() == concursoId).toList();
    final topicos = _decodificarLista(prefs.getString('ct_topicos'));
    final itens = [
      for (final m in materias)
        () {
          final total = topicos
              .where(
                (t) => (t['materiaId'] ?? '').toString() == m['id'].toString(),
              )
              .length;
          final nome = (m['nome'] ?? m['titulo'] ?? 'Matéria').toString();
          return total == 0 ? nome : '$nome ($total tópicos)';
        }(),
    ]..sort();
    if (mounted) setState(() => _materiasExistentes = itens);
  }

  @override
  void dispose() {
    _nomeController.dispose();
    _cargoController.dispose();
    _bancaController.dispose();
    _salarioController.dispose();
    _busca.fechar();
    _jsonController.dispose();
    super.dispose();
  }

  // ── Escolher e ler um arquivo .json do dispositivo via file_selector ──
  Future<void> _escolherArquivoJSON() async {
    setState(() => _erroImportacao = null);
    try {
      const XTypeGroup typeGroup = XTypeGroup(
        label: 'Arquivos JSON',
        extensions: ['json'],
      );

      final XFile? arquivo = await openFile(acceptedTypeGroups: [typeGroup]);
      if (arquivo == null) return;

      final texto = await arquivo.readAsString();
      setState(() {
        _jsonController.text = texto;
        _nomeArquivoImportado = arquivo.name;
      });
      _processarJSON();
    } catch (e) {
      // Usuário já vê a mensagem de erro na tela (`_erroImportacao`); loga
      // também para investigar falhas recorrentes de leitura de arquivo.
      logErroTratado('TelaCadastroEdital._escolherArquivoJSON', e);
      setState(() => _erroImportacao = 'Erro ao abrir o arquivo: $e');
    }
  }

  /// Preenche nome, banca, cargo e salário vindos do JSON, mas só nos campos
  /// ainda vazios: nunca sobrescreve o que o usuário digitou ou já salvou.
  void _preencherCabecalho(CabecalhoEditalJson c) {
    void se(TextEditingController ctrl, String? valor) {
      if (valor != null && ctrl.text.trim().isEmpty) ctrl.text = valor;
    }

    se(_nomeController, c.nome);
    se(_bancaController, c.banca);
    se(_cargoController, c.cargo);
    se(_salarioController, c.salario);
  }

  /// Edital novo vindo de JSON: se a prova já passou (ou todos os eventos já
  /// passaram) cadastra como Pré-Edital; se há prova futura, preenche a data.
  /// Nunca sobrescreve uma data que o usuário já escolheu nem mexe em edição.
  void _aplicarModoPelosEventos() {
    _avisoModoAuto = null;
    if (widget._emEdicao || _dataProva != null) return;
    final sugestao = EventoConcurso.sugerirModo(
      EventoConcurso.doJsonIa(_eventosJson, concursoId: ''),
    );
    if (sugestao == null) return;
    if (sugestao.preEdital) {
      _isPreEdital = true;
      _avisoModoAuto =
          'As datas do arquivo já passaram: cadastrado como Pré-Edital.';
    } else {
      _isPreEdital = false;
      _dataProva = sugestao.dataProva;
      _avisoModoAuto = 'Data da prova preenchida pelo arquivo.';
    }
  }

  void _processarJSON() {
    final texto = _jsonController.text.trim();
    if (texto.isEmpty) {
      setState(() {
        _materiasImportadas = [];
        _erroImportacao = null;
      });
      return;
    }
    try {
      final decodificado = jsonDecode(texto);
      _eventosJson = decodificado is Map ? decodificado['eventos'] : null;
      _preencherCabecalho(CabecalhoEditalJson.doJson(decodificado));
      _aplicarModoPelosEventos();
      List<dynamic> listaMaterias;
      if (decodificado is Map && decodificado['materias'] is List) {
        listaMaterias = decodificado['materias'] as List;
      } else if (decodificado is List) {
        listaMaterias = decodificado;
      } else {
        throw const FormatException(
          'Formato não reconhecido — esperava um objeto com "materias" ou uma lista.',
        );
      }

      final materias = listaMaterias
          .map((m) {
            if (m is String) {
              return _MateriaTemp(m, []);
            }
            if (m is Map) {
              final nome = (m['nome'] ?? m['name'] ?? 'Matéria sem nome')
                  .toString();
              final topicosJson = (m['topicos'] is List)
                  ? m['topicos'] as List
                  : [];
              final topicos = topicosJson.map((t) {
                if (t is String) return _TopicoTemp(t, []);
                if (t is Map) {
                  final nomeTopico =
                      (t['nome'] ?? t['name'] ?? 'Tópico sem nome').toString();
                  final subsJson = (t['subtopicos'] is List)
                      ? t['subtopicos'] as List
                      : [];
                  final subs = subsJson
                      .map((s) {
                        if (s is String) return s;
                        if (s is Map) {
                          return (s['nome'] ?? s['name'] ?? '').toString();
                        }
                        return s.toString();
                      })
                      .where((s) => s.trim().isNotEmpty)
                      .toList();
                  return _TopicoTemp(nomeTopico, subs);
                }
                return _TopicoTemp(t.toString(), <String>[]);
              }).toList();
              return _MateriaTemp(nome, topicos);
            }
            return _MateriaTemp(m.toString(), <_TopicoTemp>[]);
          })
          .where((m) => m.nome.trim().isNotEmpty)
          .toList();

      setState(() {
        _materiasImportadas = materias;
        _erroImportacao = materias.isEmpty
            ? 'Nenhuma matéria encontrada nesse JSON.'
            : null;
      });
    } catch (e) {
      // Usuário já vê a mensagem de erro na tela (`_erroImportacao`); loga
      // também para investigar padrões recorrentes de JSON inválido.
      logErroTratado('TelaCadastroEdital._processarJSON', e);
      setState(() {
        _materiasImportadas = [];
        _erroImportacao = 'JSON inválido: $e';
      });
    }
  }

  int get _totalTopicosImportados =>
      _materiasImportadas.fold(0, (acc, m) => acc + m.topicos.length);
  int get _totalSubtopicosImportados => _materiasImportadas.fold(
    0,
    (acc, m) => acc + m.topicos.fold(0, (a2, t) => a2 + t.subtopicos.length),
  );

  Future<void> _verPromptDeExtracao() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        builder: (context, scrollController) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Prompt pronto pra IA',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const Text(
                'Copie, cole numa IA (ChatGPT, Claude, Gemini etc.) junto '
                'com o texto ou PDF do edital, e depois cole a resposta '
                'dela aqui embaixo, no campo de JSON.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: SingleChildScrollView(
                  controller: scrollController,
                  child: SelectableText(
                    kPromptExtracaoEdital,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                icon: const Icon(Icons.copy),
                label: const Text('Copiar prompt'),
                onPressed: () async {
                  await Clipboard.setData(
                    const ClipboardData(text: kPromptExtracaoEdital),
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Prompt copiado.')),
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _salvarEdital() async {
    if (_nomeController.text.trim().isEmpty ||
        _bancaController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Preencha ao menos o nome e a banca.')),
      );
      setState(() => _passoAtual = _passos.indexOf(_Passo.gerais));
      return;
    }

    setState(() => _salvando = true);

    final emEdicao = widget._emEdicao;
    final concursoId = emEdicao
        ? widget.concursoExistente!['id'].toString()
        : 'concurso_${DateTime.now().millisecondsSinceEpoch}';

    final concursoAtualizado = {
      if (emEdicao) ...widget.concursoExistente!,
      'id': concursoId,
      'nome': _nomeController.text.trim(),
      'cargo': _cargoController.text.trim(),
      'banca': _bancaController.text.trim(),
      if (_salarioController.text.trim().isNotEmpty ||
          (emEdicao && widget.concursoExistente!.containsKey('salario')))
        'salario': _salarioController.text.trim(),
      if (_logoBase64 != null) 'logoBase64': _logoBase64,
      'preEdital': _isPreEdital,
      'data_prova': _isPreEdital || _dataProva == null
          ? null
          : _dataProva!.toIso8601String(),
      if (!emEdicao) 'contarEstatisticas': true,
      if (!emEdicao) 'origem': 'mobile',
      if (!emEdicao) 'criadoEm': DateTime.now().toIso8601String(),
      'atualizadoEm': DateTime.now().toIso8601String(),
    };

    final novasMaterias = <Map<String, dynamic>>[];
    final novosTopicos = <Map<String, dynamic>>[];
    final novosSubtopicos = <Map<String, dynamic>>[];

    for (final m in _materiasImportadas) {
      final materiaId =
          'materia_${DateTime.now().microsecondsSinceEpoch}_${novasMaterias.length}_${m.nome.hashCode}';
      novasMaterias.add({
        'id': materiaId,
        'concursoId': concursoId,
        'nome': m.nome,
      });

      for (final t in m.topicos) {
        final topicoId =
            'topico_${DateTime.now().microsecondsSinceEpoch}_${novosTopicos.length}_${t.nome.hashCode}';
        novosTopicos.add({
          'id': topicoId,
          'materiaId': materiaId,
          'nome': t.nome,
          'estudado': false,
        });

        for (final s in t.subtopicos) {
          final subtopicoId =
              'subtopico_${DateTime.now().microsecondsSinceEpoch}_${novosSubtopicos.length}_${s.hashCode}';
          novosSubtopicos.add({
            'id': subtopicoId,
            'topicoId': topicoId,
            'nome': s,
            'estudado': false,
          });
        }
      }
    }

    final prefs = await AppStorage.getInstance();

    final concursosAtuais = _decodificarLista(prefs.getString('ct_concursos'));
    final indiceExistente = concursosAtuais.indexWhere(
      (c) => c['id'].toString() == concursoId,
    );
    if (indiceExistente >= 0) {
      concursosAtuais[indiceExistente] = concursoAtualizado;
    } else {
      concursosAtuais.add(concursoAtualizado);
    }
    await prefs.setString('ct_concursos', jsonEncode(concursosAtuais));

    if (novasMaterias.isNotEmpty) {
      final materiasAtuais = _decodificarLista(prefs.getString('ct_materias'));
      materiasAtuais.addAll(novasMaterias);
      await prefs.setString('ct_materias', jsonEncode(materiasAtuais));
    }
    if (novosTopicos.isNotEmpty) {
      final topicosAtuais = _decodificarLista(prefs.getString('ct_topicos'));
      topicosAtuais.addAll(novosTopicos);
      await prefs.setString('ct_topicos', jsonEncode(topicosAtuais));
    }
    if (novosSubtopicos.isNotEmpty) {
      final subtopicosAtuais = _decodificarLista(
        prefs.getString('ct_subtopicos'),
      );
      subtopicosAtuais.addAll(novosSubtopicos);
      await prefs.setString('ct_subtopicos', jsonEncode(subtopicosAtuais));
    }

    final eventos = EventoConcurso.doJsonIa(
      _eventosJson,
      concursoId: concursoId,
    );
    if (eventos.isNotEmpty) {
      await AgendaService.adicionarEventos(eventos, prefs);
      if (_dataProva == null && !_isPreEdital) {
        final prova = eventos.where((e) => e.tipo == TipoEvento.prova);
        if (prova.isNotEmpty) {
          concursoAtualizado['data_prova'] = prova.first.data.toIso8601String();
          final lista = _decodificarLista(prefs.getString('ct_concursos'));
          final i = lista.indexWhere((c) => c['id'].toString() == concursoId);
          if (i >= 0) {
            lista[i] = concursoAtualizado;
            await prefs.setString('ct_concursos', jsonEncode(lista));
          }
        }
      }
    }

    setState(() => _salvando = false);

    if (mounted) {
      Navigator.pop(context, true);
    }
  }

  List<Map<String, dynamic>> _decodificarLista(String? json) {
    if (json == null || json.isEmpty) return [];
    try {
      final decodificado = jsonDecode(json);
      if (decodificado is List) {
        return decodificado
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
    } catch (e) {
      // Coleção salva em formato antigo/corrompido: trata como vazia — a
      // pré-visualização de matérias importadas segue sem esses dados.
      logErroTratado('TelaCadastroEdital._decodificarLista', e);
    }
    return [];
  }

  Widget _camposGerais() => Column(
    children: [
      TextFormField(
        controller: _nomeController,
        decoration: const InputDecoration(
          labelText: 'Nome da Instituição ou Concurso *',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 12),
      TextFormField(
        controller: _cargoController,
        decoration: const InputDecoration(
          labelText: 'Cargo / Área',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 12),
      TextFormField(
        controller: _bancaController,
        decoration: const InputDecoration(
          labelText: 'Banca organizadora *',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 12),
      TextFormField(
        controller: _salarioController,
        keyboardType: TextInputType.text,
        decoration: InputDecoration(
          labelText: 'Valor do cargo (remuneração)',
          hintText: 'Ex.: R\$ 16.040,88',
          border: const OutlineInputBorder(),
          suffixIcon: kIsWeb
              ? null
              : IconButton(
                  tooltip: 'Buscar valor na Internet',
                  icon: const Icon(Icons.search),
                  onPressed: _buscando ? null : _buscarSalario,
                ),
        ),
      ),
      const SizedBox(height: 12),
      _blocoIcone(),
    ],
  );

  Widget _blocoIcone() {
    Widget previa = const Icon(Icons.account_balance, size: 28);
    final b64 = _logoBase64;
    if (b64 != null && b64.contains('base64,')) {
      try {
        previa = Image.memory(
          base64Decode(b64.split('base64,')[1]),
          width: 48,
          height: 48,
          fit: BoxFit.contain,
        );
      } catch (e) {
        logErroTratado('TelaCadastroEdital._blocoIcone', e);
      }
    }
    return Row(
      children: [
        SizedBox(width: 48, height: 48, child: Center(child: previa)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            _logoBase64 == null ? 'Ícone do órgão' : 'Ícone do órgão definido',
          ),
        ),
        if (_logoBase64 != null)
          IconButton(
            tooltip: 'Remover ícone',
            icon: const Icon(Icons.close),
            onPressed: () => setState(() => _logoBase64 = null),
          ),
        if (!kIsWeb)
          OutlinedButton.icon(
            onPressed: _buscando ? null : _buscarIcone,
            icon: const Icon(Icons.image_search),
            label: const Text('Buscar na Internet'),
          ),
      ],
    );
  }

  void _aviso(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _buscarIcone() async {
    final nome = _nomeController.text.trim();
    if (nome.length < 3) {
      _aviso('Digite o nome do órgão ou concurso para buscar o ícone.');
      return;
    }
    setState(() => _buscando = true);
    try {
      final candidatos = await _busca.buscarLogos(nome);
      if (!mounted) return;
      if (candidatos.isEmpty) {
        _aviso('Nenhum ícone encontrado para "$nome".');
        return;
      }
      final escolhido = await showDialog<LogoCandidato>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Escolha o ícone'),
          children: [
            for (final c in candidatos)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, c),
                child: Row(
                  children: [
                    Image.network(
                      c.url.toString(),
                      headers: BuscaOnlineEdital.cabecalhosImagem,
                      width: 40,
                      height: 40,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.broken_image, size: 40),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(c.titulo),
                          Text(c.fonte, style: const TextStyle(fontSize: 11)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
      if (escolhido == null) return;
      final dataUri = await _busca.baixarLogoComoDataUri(escolhido.url);
      if (mounted) setState(() => _logoBase64 = dataUri);
    } catch (e) {
      logErroTratado('TelaCadastroEdital._buscarIcone', e);
      _aviso('Não foi possível buscar o ícone. Verifique a conexão.');
    } finally {
      if (mounted) setState(() => _buscando = false);
    }
  }

  Future<void> _buscarSalario() async {
    final cargo = _cargoController.text.trim();
    if (cargo.isEmpty) {
      _aviso('Preencha o cargo para buscar o valor.');
      return;
    }
    setState(() => _buscando = true);
    try {
      final candidatos = await _busca.buscarSalarios(
        _nomeController.text,
        cargo,
      );
      if (!mounted) return;
      if (candidatos.isEmpty) {
        _aviso('Nenhum valor encontrado. Digite manualmente.');
        return;
      }
      final escolhido = await showDialog<SalarioCandidato>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Valores encontrados'),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                'Vêm de resultados de busca e podem estar errados ou ser de outro cargo. Confira no edital.',
                style: TextStyle(fontSize: 12),
              ),
            ),
            for (final c in candidatos)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, c),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.valor,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      c.oficial ? '${c.fonte} (site oficial)' : c.fonte,
                      style: const TextStyle(fontSize: 11),
                    ),
                    Text(
                      c.contexto,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
      if (escolhido != null && mounted) {
        setState(() => _salarioController.text = escolhido.valor);
      }
    } catch (e) {
      logErroTratado('TelaCadastroEdital._buscarSalario', e);
      _aviso('Não foi possível buscar o valor. Verifique a conexão.');
    } finally {
      if (mounted) setState(() => _buscando = false);
    }
  }

  Widget _camposData() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SwitchListTile(
        title: const Text('Modo Pré-Edital'),
        subtitle: const Text('Ainda não há data definida.'),
        value: _isPreEdital,
        activeThumbColor: context.cores.marca,
        onChanged: (val) {
          setState(() {
            _isPreEdital = val;
            _avisoModoAuto = null;
          });
        },
      ),
      if (_avisoModoAuto != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            _avisoModoAuto!,
            key: const Key('aviso-modo-auto'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      if (!_isPreEdital) ...[
        const SizedBox(height: 16),
        OutlinedButton.icon(
          icon: const Icon(Icons.calendar_today),
          label: Text(
            _dataProva == null
                ? 'Selecionar Data da Prova *'
                : 'Data da Prova: ${_dataProva!.toIso8601String().substring(0, 10)}',
          ),
          onPressed: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _dataProva ?? DateTime.now(),
              firstDate: DateTime.now(),
              lastDate: DateTime(2100),
            );
            if (picked != null) {
              setState(() => _dataProva = picked);
            }
          },
        ),
      ],
    ],
  );

  Widget _camposImportacao() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (widget._emEdicao) ...[
        Text(
          _materiasExistentes.isEmpty
              ? 'Este edital ainda não tem matérias.'
              : 'Matérias deste edital (${_materiasExistentes.length}) — '
                    'continuam salvas; importar só acrescenta novas:',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
        for (final nome in _materiasExistentes)
          Padding(
            padding: const EdgeInsets.only(left: 8, top: 2),
            child: Text('• $nome', style: const TextStyle(fontSize: 12)),
          ),
        const SizedBox(height: 16),
      ],
      OutlinedButton.icon(
        onPressed: _verPromptDeExtracao,
        icon: const Icon(Icons.auto_awesome_outlined),
        label: const Text('Ver prompt pronto pra IA'),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: _escolherArquivoJSON,
        icon: const Icon(Icons.upload_file),
        label: Text(
          _nomeArquivoImportado ??
              (usarLayoutDesktop()
                  ? 'Escolher arquivo .json'
                  : 'Escolher arquivo .json do celular'),
        ),
      ),
      const SizedBox(height: 12),
      const Row(
        children: [
          Expanded(child: Divider()),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              'ou cole o texto',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ),
          Expanded(child: Divider()),
        ],
      ),
      const SizedBox(height: 12),
      TextFormField(
        controller: _jsonController,
        maxLines: 6,
        onChanged: (_) => _processarJSON(),
        decoration: const InputDecoration(
          labelText: 'JSON das matérias/tópicos',
          hintText:
              '{"materias":[{"nome":"Português","topicos":[{"nome":"Crase","subtopicos":[{"nome":"Casos obrigatórios"}]}]}]}',
          border: OutlineInputBorder(),
          alignLabelWithHint: true,
        ),
        style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
      ),
      if (_erroImportacao != null) ...[
        const SizedBox(height: 8),
        Text(
          _erroImportacao!,
          style: TextStyle(color: context.cores.erro, fontSize: 12),
        ),
      ],
      if (_materiasImportadas.isNotEmpty) ...[
        const SizedBox(height: 16),
        Text(
          '${_materiasImportadas.length} matéria(s) • $_totalTopicosImportados tópico(s) • $_totalSubtopicosImportados subtópico(s) encontrados',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: context.cores.sucesso,
          ),
        ),
        const SizedBox(height: 8),
        ..._materiasImportadas.map(
          (m) => Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              '• ${m.nome}${m.topicos.isNotEmpty ? " (${m.topicos.length} tópicos)" : ""}',
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ),
      ],
    ],
  );

  Widget _resumo(bool emEdicao) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: context.cores.marca.withValues(alpha: 0.05),
      border: Border.all(color: context.cores.marca.withValues(alpha: 0.3)),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          emEdicao ? 'Resumo das Alterações' : 'Resumo do Concurso',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Text(
          'Nome: ${_nomeController.text.isEmpty ? "—" : _nomeController.text}',
        ),
        Text(
          'Banca: ${_bancaController.text.isEmpty ? "—" : _bancaController.text}',
        ),
        Text(
          'Status: ${_isPreEdital ? "Pré-Edital" : (_dataProva == null ? "Pós-Edital (Sem data)" : "Data: ${_dataProva!.toIso8601String().substring(0, 10)}")}',
        ),
        if (emEdicao)
          Text(
            'Matérias já no edital (mantidas): ${_materiasExistentes.length}',
          ),
        Text(
          '${emEdicao ? "Novas matérias" : "Matérias importadas"}: ${_materiasImportadas.length}',
        ),
        Text('Tópicos importados: $_totalTopicosImportados'),
        Text('Subtópicos importados: $_totalSubtopicosImportados'),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (usarLayoutDesktop()) return _construirDesktop(context);

    final emEdicao = widget._emEdicao;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          emEdicao ? 'Editar Edital' : 'Cadastrar Edital',
          style: const TextStyle(fontSize: 18),
        ),
        elevation: 1,
      ),
      body: Stepper(
        // O Stepper exige número fixo de etapas; mudar de modo muda a lista.
        key: ValueKey(_passos.length),
        currentStep: _passoAtual,
        onStepContinue: () {
          if (_passos[_passoAtual] == _Passo.modo && _modo == null) {
            _aviso('Escolha como quer cadastrar o edital.');
            return;
          }
          if (_passoAtual < _ultimoPasso) {
            setState(() => _passoAtual += 1);
          } else {
            _salvarEdital();
          }
        },
        onStepCancel: () {
          if (_passoAtual > 0) {
            setState(() => _passoAtual -= 1);
          } else {
            Navigator.pop(context);
          }
        },
        controlsBuilder: (BuildContext context, ControlsDetails details) {
          return Padding(
            padding: const EdgeInsets.only(top: 24.0),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: ElevatedButton(
                    onPressed: _salvando ? null : details.onStepContinue,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.cores.marca,
                      foregroundColor: Colors.white,
                    ),
                    child: _salvando
                        ? const SizedBox(
                            height: 16,
                            width: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            _passoAtual == _ultimoPasso
                                ? (emEdicao
                                      ? '✓ Salvar Alterações'
                                      : '✓ Salvar e Concluir')
                                : 'Próximo →',
                          ),
                  ),
                ),
                if (_passoAtual > 0) ...[
                  const SizedBox(width: 12),
                  TextButton(
                    onPressed: _salvando ? null : details.onStepCancel,
                    child: const Text(
                      'Voltar',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
        steps: [
          for (var i = 0; i < _passos.length; i++) _montarPasso(i, emEdicao),
        ],
      ),
    );
  }

  Step _montarPasso(int i, bool emEdicao) {
    final passo = _passos[i];
    final estado = _passoAtual > i ? StepState.complete : StepState.indexed;
    switch (passo) {
      case _Passo.modo:
        return Step(
          title: const Text('Como cadastrar'),
          subtitle: const Text('Importar JSON ou digitar'),
          isActive: _passoAtual >= i,
          state: estado,
          content: _camposModo(),
        );
      case _Passo.gerais:
        return Step(
          title: const Text('Informações gerais'),
          subtitle: const Text('Nome, logos e banca'),
          isActive: _passoAtual >= i,
          state: estado,
          content: _camposGerais(),
        );
      case _Passo.data:
        return Step(
          title: const Text('Data da prova'),
          subtitle: const Text('Timer ou modo pré-edital'),
          isActive: _passoAtual >= i,
          state: estado,
          content: _camposData(),
        );
      case _Passo.importar:
        return Step(
          title: Text(emEdicao ? 'Adicionar matérias' : 'Importar edital'),
          subtitle: Text(
            emEdicao
                ? 'Opcional — arquivo ou texto'
                : 'Arquivo .json ou colar texto',
          ),
          isActive: _passoAtual >= i,
          state: estado,
          content: _camposImportacao(),
        );
      case _Passo.resumo:
        return Step(
          title: const Text('Revisar e salvar'),
          isActive: _passoAtual >= i,
          content: _resumo(emEdicao),
        );
    }
  }
}

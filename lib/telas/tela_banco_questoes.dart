import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../modelos/questao.dart';
import '../servicos/backup_licenca_service.dart';
import '../servicos/banco_questoes_service.dart';
import '../servicos/importacao_questoes_service.dart';
import '../servicos/premium_gate.dart';
import '../servicos/premium_servidor.dart';
import 'tela_correcao_discursiva.dart';
import '../widgets/paywall_sheet.dart';

/// Banco de questões de concursos (issue #34).
///
/// Sem fonte licenciada ou gerada automaticamente: o usuário cadastra as
/// próprias questões (copiando de onde já tem assinatura, ex. QConcursos,
/// Gran Cursos) e filtra por banca/ano/concurso/matéria/tópico. Pode
/// salvar um filtro como "caderno" nomeado pra reabrir depois.
///
/// Recurso Premium: todo o acesso é bloqueado sem assinatura ativa, igual
/// ao PremiumGate já usado em outras telas pagas.
class TelaBancoQuestoes extends StatefulWidget {
  const TelaBancoQuestoes({super.key, this.servico, this.servidor});

  final BancoQuestoesService? servico;
  final PremiumServidor? servidor;

  @override
  State<TelaBancoQuestoes> createState() => _TelaBancoQuestoesState();
}

class _TelaBancoQuestoesState extends State<TelaBancoQuestoes> {
  late final BancoQuestoesService _servico =
      widget.servico ?? BancoQuestoesService();
  final BackupLicencaService _backup = BackupLicencaService();
  final ImportacaoQuestoesService _importacao = ImportacaoQuestoesService();

  FiltroQuestoes _filtro = const FiltroQuestoes();
  List<Questao> _questoes = [];
  List<Caderno> _cadernos = [];
  Map<String, List<String>> _opcoesFiltro = {};
  bool _carregando = true;
  int? _questaoExpandidaIndex;

  bool get _premium => PremiumGate.instance.currentValue;
  bool _correcaoDisponivel = false;

  Future<void> _consultarCorrecao() async {
    final disponivel = await (widget.servidor ?? PremiumServidor()).disponivel(
      '/api/premium/correcao',
      'habilitada',
    );
    if (mounted) setState(() => _correcaoDisponivel = disponivel);
  }

  @override
  void initState() {
    super.initState();
    PremiumGate.instance.premiumNotifier.addListener(_premiumMudou);
    if (_premium) _carregar();
    _consultarCorrecao();
  }

  @override
  void dispose() {
    PremiumGate.instance.premiumNotifier.removeListener(_premiumMudou);
    super.dispose();
  }

  /// Quem ativa a licença pelo botão da tela bloqueada vê o banco sem
  /// precisar sair e voltar.
  void _premiumMudou() {
    if (!mounted) return;
    setState(() {});
    if (_premium) _carregar();
  }

  Future<void> _carregar() async {
    setState(() => _carregando = true);
    final questoes = await _servico.listarQuestoes(filtro: _filtro);
    final cadernos = await _servico.listarCadernos();
    final opcoes = <String, List<String>>{};
    for (final coluna in const [
      'banca',
      'ano',
      'concurso',
      'materia',
      'topico',
    ]) {
      opcoes[coluna] = await _servico.valoresDistintos(coluna);
    }
    if (!mounted) return;
    setState(() {
      _questoes = questoes;
      _cadernos = cadernos;
      _opcoesFiltro = opcoes;
      _carregando = false;
      _questaoExpandidaIndex = null;
    });
  }

  Future<void> _abrirFormularioNovaQuestao() async {
    final questao = await showModalBottomSheet<Questao>(
      context: context,
      isScrollControlled: true,
      builder: (context) => const _FormularioQuestao(),
    );
    if (questao == null) return;
    await _servico.adicionarQuestao(questao);
    await _carregar();
  }

  Future<void> _salvarCadernoAtual() async {
    if (_filtro.vazio) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Escolha pelo menos um filtro antes de salvar.'),
        ),
      );
      return;
    }
    final nome = await showDialog<String>(
      context: context,
      builder: (context) => const _DialogoNomeCaderno(),
    );
    if (nome == null || nome.trim().isEmpty) return;
    await _servico.salvarCaderno(nome.trim(), _filtro);
    await _carregar();
  }

  Future<void> _abrirCaderno(Caderno caderno) async {
    setState(() => _filtro = caderno.filtro);
    await _carregar();
  }

  Future<void> _excluirCaderno(Caderno caderno) async {
    await _servico.excluirCaderno(caderno.id);
    await _carregar();
  }

  /// Cria o backup local e, ao final, oferece enviar pro Google Drive
  /// através do share nativo do Android -- sem integração direta com a
  /// API do Drive (bloqueio de credenciais OAuth, ver issue #34/#16).
  Future<void> _criarEOferecerBackup() async {
    final arquivo = await _backup.criarBackup();
    if (!mounted) return;
    final enviar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Backup criado'),
        content: Text(
          'Backup salvo no aparelho:\n${arquivo.path}\n\n'
          'Quer enviar agora para o Google Drive (ou outro app)?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Só manter no aparelho'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Enviar'),
          ),
        ],
      ),
    );
    if (enviar == true) {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(arquivo.path)],
          subject: 'Backup do Banco de Questões',
        ),
      );
    }
  }

  Future<void> _restaurarBackup() async {
    final arquivo = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'Backup JSON', extensions: ['json']),
      ],
    );
    if (arquivo == null) return;
    try {
      final resultado = await _backup.restaurarBackup(File(arquivo.path));
      if (!mounted) return;
      await _carregar();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Restaurado: ${resultado.questoesRestauradas} questão(ões) e '
            '${resultado.cadernosRestaurados} caderno(s) novo(s).',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Falha ao restaurar: $e')));
    }
  }

  /// Formato em docs/questoes/formato-importacao.md.
  Future<void> _importarQuestoes() async {
    final arquivo = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'Questões JSON', extensions: ['json']),
      ],
    );
    if (arquivo == null) return;
    try {
      if (await arquivo.length() > ImportacaoQuestoesService.maxCaracteres) {
        throw const FormatException('Arquivo grande demais (5 MB).');
      }
      final resultado = await _importacao.importar(
        await arquivo.readAsString(),
      );
      if (!mounted) return;
      await _carregar();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${resultado.importadas} importada(s), '
            '${resultado.duplicadas} já existia(m), '
            '${resultado.invalidas} descartada(s) por erro.',
          ),
        ),
      );
    } on FormatException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Falha ao importar: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_premium) return const _TelaBloqueada();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Banco de Questões'),
        actions: [
          if (_correcaoDisponivel)
            IconButton(
              icon: const Icon(Icons.rate_review_outlined),
              tooltip: 'Corrigir discursiva',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const TelaCorrecaoDiscursiva(),
                ),
              ),
            ),
          PopupMenuButton<String>(
            tooltip: 'Importar e backup',
            onSelected: (valor) {
              if (valor == 'backup') _criarEOferecerBackup();
              if (valor == 'restaurar') _restaurarBackup();
              if (valor == 'importar') _importarQuestoes();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'importar',
                child: Text('Importar questões (JSON)'),
              ),
              PopupMenuItem(value: 'backup', child: Text('Criar backup')),
              PopupMenuItem(
                value: 'restaurar',
                child: Text('Restaurar backup'),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: null,
        onPressed: _abrirFormularioNovaQuestao,
        tooltip: 'Adicionar questão',
        child: const Icon(Icons.add),
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _carregar,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _filtros(),
                  const SizedBox(height: 8),
                  if (_cadernos.isNotEmpty) ...[
                    Text(
                      'Cadernos salvos',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _cadernos
                          .map(
                            (c) => InputChip(
                              label: Text(c.nome),
                              onPressed: () => _abrirCaderno(c),
                              onDeleted: () => _excluirCaderno(c),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 16),
                  ],
                  Row(
                    children: [
                      Text(
                        '${_questoes.length} questão(ões)',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: _salvarCadernoAtual,
                        icon: const Icon(Icons.bookmark_add_outlined),
                        label: const Text('Salvar caderno'),
                      ),
                    ],
                  ),
                  if (_questoes.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(
                        child: Text(
                          'Nenhuma questão cadastrada com esse filtro.\n'
                          'Toque em "+" pra adicionar.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  else
                    ..._questoes.asMap().entries.map(
                      (entry) => _CartaoQuestao(
                        questao: entry.value,
                        expandida: _questaoExpandidaIndex == entry.key,
                        onTap: () => setState(() {
                          _questaoExpandidaIndex =
                              _questaoExpandidaIndex == entry.key
                              ? null
                              : entry.key;
                        }),
                        onExcluir: () async {
                          await _servico.excluirQuestao(entry.value.id);
                          await _carregar();
                        },
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  Widget _filtros() {
    Widget seletor(
      String coluna,
      String rotulo,
      String valorAtual,
      void Function(String) onChange,
    ) {
      final opcoes = _opcoesFiltro[coluna] ?? const <String>[];
      return DropdownButtonFormField<String>(
        initialValue: valorAtual.isEmpty ? '' : valorAtual,
        decoration: InputDecoration(
          labelText: rotulo,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        items: [
          const DropdownMenuItem(value: '', child: Text('Todas')),
          ...opcoes.map((o) => DropdownMenuItem(value: o, child: Text(o))),
        ],
        onChanged: (v) => onChange(v ?? ''),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: seletor(
                'banca',
                'Banca',
                _filtro.banca,
                (v) => _aplicarFiltro(_filtro.copyWith(banca: v)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: seletor(
                'ano',
                'Ano',
                _filtro.ano,
                (v) => _aplicarFiltro(_filtro.copyWith(ano: v)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        seletor(
          'concurso',
          'Concurso',
          _filtro.concurso,
          (v) => _aplicarFiltro(_filtro.copyWith(concurso: v)),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: seletor(
                'materia',
                'Matéria',
                _filtro.materia,
                (v) => _aplicarFiltro(_filtro.copyWith(materia: v)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: seletor(
                'topico',
                'Tópico',
                _filtro.topico,
                (v) => _aplicarFiltro(_filtro.copyWith(topico: v)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _aplicarFiltro(FiltroQuestoes novo) {
    setState(() => _filtro = novo);
    _carregar();
  }
}

class _TelaBloqueada extends StatelessWidget {
  const _TelaBloqueada();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Banco de Questões')),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.workspace_premium_outlined,
              size: 56,
              color: Colors.amber,
            ),
            const SizedBox(height: 16),
            const Text(
              'O Banco de Questões é um recurso Premium.',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Cadastre suas próprias questões, filtre por banca/ano/'
              'concurso/matéria/tópico e salve cadernos.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => PaywallSheet.show(context),
              child: const Text('Assinar Premium'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CartaoQuestao extends StatelessWidget {
  const _CartaoQuestao({
    required this.questao,
    required this.expandida,
    required this.onTap,
    required this.onExcluir,
  });

  final Questao questao;
  final bool expandida;
  final VoidCallback onTap;
  final VoidCallback onExcluir;

  @override
  Widget build(BuildContext context) {
    final metadados = [
      questao.banca,
      questao.ano,
      questao.concurso,
      questao.materia,
      questao.topico,
    ].where((v) => v.isNotEmpty).join(' · ');
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      metadados.isEmpty ? 'Sem metadados' : metadados,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 20),
                    tooltip: 'Excluir questão',
                    onPressed: onExcluir,
                  ),
                ],
              ),
              Text(questao.enunciado),
              if (expandida) ...[
                const SizedBox(height: 8),
                ...questao.alternativas.asMap().entries.map((e) {
                  final correta = e.key == questao.gabarito;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          correta ? Icons.check_circle : Icons.circle_outlined,
                          size: 18,
                          color: correta ? Colors.green : null,
                        ),
                        const SizedBox(width: 6),
                        Expanded(child: Text(e.value)),
                      ],
                    ),
                  );
                }),
                if (questao.comentario.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    questao.comentario,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _FormularioQuestao extends StatefulWidget {
  const _FormularioQuestao();

  @override
  State<_FormularioQuestao> createState() => _FormularioQuestaoState();
}

class _FormularioQuestaoState extends State<_FormularioQuestao> {
  final _formKey = GlobalKey<FormState>();
  final _enunciado = TextEditingController();
  final _banca = TextEditingController();
  final _ano = TextEditingController();
  final _concurso = TextEditingController();
  final _materia = TextEditingController();
  final _topico = TextEditingController();
  final _comentario = TextEditingController();
  final List<TextEditingController> _alternativas = [
    TextEditingController(),
    TextEditingController(),
  ];
  int _gabarito = 0;

  @override
  void dispose() {
    _enunciado.dispose();
    _banca.dispose();
    _ano.dispose();
    _concurso.dispose();
    _materia.dispose();
    _topico.dispose();
    _comentario.dispose();
    for (final c in _alternativas) {
      c.dispose();
    }
    super.dispose();
  }

  void _adicionarAlternativa() {
    setState(() => _alternativas.add(TextEditingController()));
  }

  void _removerAlternativa(int index) {
    setState(() {
      _alternativas.removeAt(index).dispose();
      if (_gabarito >= _alternativas.length) {
        _gabarito = _alternativas.length - 1;
      }
    });
  }

  void _salvar() {
    if (!_formKey.currentState!.validate()) return;
    final alternativas = _alternativas
        .map((c) => c.text.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    if (alternativas.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe pelo menos 2 alternativas.')),
      );
      return;
    }
    final questao = Questao(
      id: 'questao_${DateTime.now().microsecondsSinceEpoch}',
      banca: _banca.text.trim(),
      ano: _ano.text.trim(),
      concurso: _concurso.text.trim(),
      materia: _materia.text.trim(),
      topico: _topico.text.trim(),
      enunciado: _enunciado.text.trim(),
      alternativas: alternativas,
      gabarito: _gabarito,
      comentario: _comentario.text.trim(),
    );
    Navigator.pop(context, questao);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: DraggableScrollableSheet(
        initialChildSize: 0.9,
        maxChildSize: 0.95,
        expand: false,
        builder: (context, scrollController) => Form(
          key: _formKey,
          child: ListView(
            controller: scrollController,
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Nova questão',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _enunciado,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Enunciado',
                  border: OutlineInputBorder(),
                ),
                validator: (v) => v == null || v.trim().isEmpty
                    ? 'Informe o enunciado.'
                    : null,
              ),
              const SizedBox(height: 12),
              Text(
                'Alternativas',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              RadioGroup<int>(
                groupValue: _gabarito,
                onChanged: (v) => setState(() => _gabarito = v ?? 0),
                child: Column(
                  children: _alternativas.asMap().entries.map((entry) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          Radio<int>(value: entry.key),
                          Expanded(
                            child: TextFormField(
                              controller: entry.value,
                              decoration: InputDecoration(
                                labelText:
                                    'Alternativa ${String.fromCharCode(65 + entry.key)}',
                                border: const OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                          if (_alternativas.length > 2)
                            IconButton(
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: () => _removerAlternativa(entry.key),
                            ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
              TextButton.icon(
                onPressed: _adicionarAlternativa,
                icon: const Icon(Icons.add),
                label: const Text('Adicionar alternativa'),
              ),
              const Divider(height: 24),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _banca,
                      decoration: const InputDecoration(
                        labelText: 'Banca',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _ano,
                      decoration: const InputDecoration(
                        labelText: 'Ano',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _concurso,
                decoration: const InputDecoration(
                  labelText: 'Concurso',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _materia,
                      decoration: const InputDecoration(
                        labelText: 'Matéria',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _topico,
                      decoration: const InputDecoration(
                        labelText: 'Tópico',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _comentario,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Comentário (opcional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _salvar,
                child: const Text('Salvar questão'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DialogoNomeCaderno extends StatefulWidget {
  const _DialogoNomeCaderno();

  @override
  State<_DialogoNomeCaderno> createState() => _DialogoNomeCadernoState();
}

class _DialogoNomeCadernoState extends State<_DialogoNomeCaderno> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Salvar caderno'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      decoration: const InputDecoration(labelText: 'Nome do caderno'),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _controller.text),
        child: const Text('Salvar'),
      ),
    ],
  );
}

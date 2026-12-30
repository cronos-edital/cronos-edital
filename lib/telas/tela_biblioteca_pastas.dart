part of 'tela_biblioteca.dart';

/// Resultado do seletor de pasta: `null` = cancelou; senão [id] (`null` = raiz).
typedef _EscolhaPasta = ({String? id});

/// Pastas e subpastas da Biblioteca: navegação, criação e organização.
extension _BibliotecaPastas on _TelaBibliotecaState {
  bool get _buscando => _busca.text.trim().isNotEmpty;

  String? _pastaDe(Map<String, dynamic> recurso) {
    final id = recurso['pastaId']?.toString();
    return (id == null || id.isEmpty || !_arvore.existe(id)) ? null : id;
  }

  /// "Direito › Constitucional" para a pasta [id].
  String _caminhoTexto(String id) =>
      _arvore.caminho(id).map((p) => p['nome'].toString()).join(' › ');

  void _abrirPasta(String? id) {
    _atualizar(() => _pastaAtualId = id);
  }

  /// Sobe um nível. Devolve `false` se já estava na raiz.
  bool _subirPasta() {
    final atual = _pastaAtualId;
    if (atual == null) return false;
    _abrirPasta(_arvore.paiEfetivo(atual));
    return true;
  }

  Widget _caminhoPastas() {
    final atual = _pastaAtualId;
    final trilha = atual == null
        ? const <Map<String, dynamic>>[]
        : _arvore.caminho(atual);
    Widget degrau(String nome, String? id, {required bool ultimo}) => InkWell(
      onTap: ultimo ? null : () => _abrirPasta(id),
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Text(
          nome,
          style: TextStyle(
            fontWeight: ultimo ? FontWeight.bold : FontWeight.normal,
            color: ultimo ? null : context.cores.marca,
          ),
        ),
      ),
    );
    return Align(
      alignment: Alignment.centerLeft,
      child: SingleChildScrollView(
        key: const Key('caminho-pastas'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            degrau('Biblioteca', null, ultimo: trilha.isEmpty),
            for (var i = 0; i < trilha.length; i++) ...[
              const Icon(Icons.chevron_right, size: 16),
              degrau(
                trilha[i]['nome'].toString(),
                trilha[i]['id'].toString(),
                ultimo: i == trilha.length - 1,
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Subpastas da pasta atual e depois os itens dela. Na busca, só itens
  /// (de qualquer pasta).
  List<Widget> _entradas(BuildContext context) {
    if (_buscando) {
      return [for (final r in _recursos) _cartaoRecurso(context, r)];
    }
    return [
      for (final p in _arvore.filhos(_pastaAtualId)) _cartaoPasta(context, p),
      for (final r in _arvore.itensDiretos(_pastaAtualId, _recursos))
        _cartaoRecurso(context, r),
    ];
  }

  Widget _cartaoPasta(BuildContext context, Map<String, dynamic> pasta) {
    final id = pasta['id'].toString();
    final n = _arvore.contarItens(id, _recursos);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        leading: Icon(Icons.folder, color: context.cores.marca),
        title: Text(
          pasta['nome'].toString(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(n == 1 ? '1 item' : '$n itens'),
        onTap: () => _abrirPasta(id),
        trailing: PopupMenuButton<String>(
          onSelected: (v) {
            if (v == 'renomear') _renomearPasta(pasta);
            if (v == 'mover') _moverPasta(pasta);
            if (v == 'excluir') _excluirPasta(pasta);
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'renomear', child: Text('Renomear')),
            PopupMenuItem(value: 'mover', child: Text('Mover pasta')),
            PopupMenuItem(value: 'excluir', child: Text('Excluir pasta')),
          ],
        ),
      ),
    );
  }

  void _avisar(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<String?> _pedirNomePasta({
    required String titulo,
    String inicial = '',
  }) => showDialog<String>(
    context: context,
    builder: (_) => _DialogoNomePasta(titulo: titulo, inicial: inicial),
  );

  Future<void> _novaPasta() async {
    final nome = await _pedirNomePasta(titulo: 'Nova pasta');
    if (nome == null) return;
    final r = await PastasBibliotecaService.criar(nome, paiId: _pastaAtualId);
    if (r.erro != null) _avisar(r.erro!);
    await _carregarRecursos();
  }

  Future<void> _renomearPasta(Map<String, dynamic> pasta) async {
    final nome = await _pedirNomePasta(
      titulo: 'Renomear pasta',
      inicial: pasta['nome'].toString(),
    );
    if (nome == null) return;
    final erro = await PastasBibliotecaService.renomear(
      pasta['id'].toString(),
      nome,
    );
    if (erro != null) _avisar(erro);
    await _carregarRecursos();
  }

  /// Escolhe uma pasta de destino numa lista em árvore. Com [mover], as
  /// pastas onde ela não pode entrar (ela mesma, descendentes, acima do
  /// limite de níveis) aparecem desativadas.
  Future<_EscolhaPasta?> _escolherPasta({
    required String titulo,
    String? mover,
    String? atual,
  }) {
    final itens = <Widget>[];
    void montar(String? paiId, int nivel) {
      for (final p in _arvore.filhos(paiId)) {
        final id = p['id'].toString();
        final livre = mover == null || _arvore.podeMover(mover, id);
        itens.add(
          ListTile(
            enabled: livre,
            contentPadding: EdgeInsets.only(left: 16.0 + 18 * nivel, right: 8),
            leading: const Icon(Icons.folder_outlined),
            title: Text(p['nome'].toString()),
            selected: id == atual,
            onTap: livre ? () => Navigator.pop(context, (id: id)) : null,
          ),
        );
        montar(id, nivel + 1);
      }
    }

    montar(null, 0);
    return showDialog<_EscolhaPasta>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(titulo),
        children: [
          SizedBox(
            width: 320,
            height: 360,
            child: ListView(
              children: [
                ListTile(
                  leading: const Icon(Icons.home_outlined),
                  title: const Text('Biblioteca (sem pasta)'),
                  selected: atual == null,
                  onTap: () => Navigator.pop(ctx, (id: null)),
                ),
                ...itens,
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _moverPasta(Map<String, dynamic> pasta) async {
    final id = pasta['id'].toString();
    final destino = await _escolherPasta(
      titulo: 'Mover “${pasta['nome']}” para…',
      mover: id,
      atual: _arvore.paiEfetivo(id),
    );
    if (destino == null) return;
    final erro = await PastasBibliotecaService.mover(id, destino.id);
    if (erro != null) _avisar(erro);
    await _carregarRecursos();
  }

  Future<void> _excluirPasta(Map<String, dynamic> pasta) async {
    final id = pasta['id'].toString();
    final subpastas = _arvore.filhos(id).length;
    final itens = _arvore.itensDiretos(id, _recursos).length;
    final pai = _arvore.paiEfetivo(id);
    final destino = pai == null ? 'a Biblioteca' : '“${_caminhoTexto(pai)}”';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Excluir a pasta “${pasta['nome']}”?'),
        content: Text(
          'Nada é apagado: $subpastas subpasta(s) e $itens item(ns) '
          'vão para $destino.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Excluir pasta'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await PastasBibliotecaService.excluir(id);
    if (_pastaAtualId == id) _pastaAtualId = pai;
    await _carregarRecursos();
  }

  Future<void> _moverRecurso(Map<String, dynamic> recurso) async {
    final destino = await _escolherPasta(
      titulo: 'Mover para…',
      atual: _pastaDe(recurso),
    );
    if (destino == null) return;
    await RecursosService.moverParaPasta(recurso['id'].toString(), destino.id);
    await _carregarRecursos();
  }

  /// Corpo da lista (celular e computador): caminho, pastas e itens.
  Widget _corpoPastas(BuildContext context, {required bool grade}) {
    final entradas = _entradas(context);
    return Column(
      children: [
        _campoBusca(),
        if (!_buscando)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: _caminhoPastas(),
          ),
        Expanded(
          child: _carregando
              ? const Center(child: CircularProgressIndicator())
              : entradas.isEmpty
              ? _semRecursos()
              : grade
              ? SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: GradeCartoes(children: entradas),
                )
              : ListView(
                  padding: const EdgeInsets.all(8).copyWith(bottom: 40),
                  children: entradas,
                ),
        ),
      ],
    );
  }
}

/// Pergunta o nome de uma pasta. O controlador pertence ao diálogo e só é
/// descartado quando ele sai da árvore (depois da animação de fechar).
class _DialogoNomePasta extends StatefulWidget {
  const _DialogoNomePasta({required this.titulo, required this.inicial});

  final String titulo;
  final String inicial;

  @override
  State<_DialogoNomePasta> createState() => _DialogoNomePastaState();
}

class _DialogoNomePastaState extends State<_DialogoNomePasta> {
  late final TextEditingController _c = TextEditingController(
    text: widget.inicial,
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _salvar() => Navigator.pop(context, _c.text);

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.titulo),
    content: TextField(
      controller: _c,
      autofocus: true,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(labelText: 'Nome da pasta'),
      onSubmitted: (_) => _salvar(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(onPressed: _salvar, child: const Text('Salvar')),
    ],
  );
}

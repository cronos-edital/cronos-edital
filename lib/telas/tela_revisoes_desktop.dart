part of 'tela_revisoes.dart';

/// Revisões no computador: atrasadas, hoje e futuras lado a lado.
extension _RevisoesDesktop on _TelaRevisoesState {
  Widget _construirDesktop(BuildContext context) {
    Widget coluna(String titulo, Widget lista) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 4),
            child: Text(titulo, style: Theme.of(context).textTheme.titleMedium),
          ),
          Expanded(child: lista),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Revisões'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: FilledButton.icon(
              onPressed: _abrirAgendarNova,
              icon: const Icon(Icons.add),
              label: const Text('Agendar revisão'),
            ),
          ),
        ],
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                coluna(
                  'Atrasadas (${_atrasadas.length})',
                  _listaRevisoes(
                    _atrasadas,
                    corDestaque: context.cores.erro,
                    mostrarAtraso: true,
                  ),
                ),
                const VerticalDivider(width: 1),
                coluna(
                  'Hoje (${_hoje.length})',
                  _listaRevisoes(_hoje, corDestaque: context.cores.alerta),
                ),
                const VerticalDivider(width: 1),
                coluna(
                  'Futuras (${_futuras.length})',
                  _listaRevisoes(_futuras, corDestaque: context.cores.marca),
                ),
              ],
            ),
    );
  }
}

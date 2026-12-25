part of 'tela_simulado_cronometrado.dart';

const _letras = [
  LogicalKeyboardKey.keyA,
  LogicalKeyboardKey.keyB,
  LogicalKeyboardKey.keyC,
  LogicalKeyboardKey.keyD,
  LogicalKeyboardKey.keyE,
];

/// Prova no computador: questão ao centro, mapa de respostas à direita.
/// Teclado: A–E marca, setas trocam de questão.
extension _ProvaDesktop on _TelaSimuladoCronometradoState {
  Widget _provaDesktop() {
    final total = _montagem!.questoes.length;
    final alternativas =
        _montagem!.questoes[_atual].questao.alternativas.length;
    void ir(int indice) {
      if (indice >= 0 && indice < total) _atualizar(() => _atual = indice);
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            ir(_atual - 1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            ir(_atual + 1),
        for (var i = 0; i < alternativas && i < _letras.length; i++)
          SingleActivator(_letras[i]): () =>
              _atualizar(() => _respostas[_atual] = i),
      },
      child: Focus(
        autofocus: true,
        child: DoisPaineis(
          lateralADireita: true,
          larguraLateral: 280,
          principal: LarguraMaxima(child: _prova()),
          lateral: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                '${_respostas.length} de $total respondidas',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < total; i++)
                    ChoiceChip(
                      label: Text('${i + 1}'),
                      showCheckmark: false,
                      selected: i == _atual,
                      avatar: _respostas.containsKey(i)
                          ? const Icon(Icons.check, size: 14)
                          : null,
                      onSelected: (_) => ir(i),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              const Text('Teclado: A–E marca a alternativa, ← → navega.'),
            ],
          ),
        ),
      ),
    );
  }
}

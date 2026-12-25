part of 'tela_flashcards.dart';

/// Flashcards no computador: números e revisão à esquerda, árvore de baralhos
/// ao lado.
extension _FlashcardsDesktop on _TelaFlashcardsMobileState {
  Widget _corpoDesktop(BuildContext context) {
    return DoisPaineis(
      larguraLateral: 360,
      lateral: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _construirGradeEstatisticas(),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _estudar(deckNode: null, escopo: 'due'),
            icon: const Icon(Icons.style),
            label: const Text('Revisar pendentes'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _abrirNovoCard(),
            icon: const Icon(Icons.add_card_outlined),
            label: const Text('Novo card'),
          ),
        ],
      ),
      principal: LarguraMaxima(
        largura: 960,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: _listaDeBaralhos(),
        ),
      ),
    );
  }
}

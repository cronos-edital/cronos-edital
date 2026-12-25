part of 'tela_historico.dart';

/// Histórico no computador: resumo e calendário à esquerda, dia escolhido no
/// painel ao lado.
extension _HistoricoDesktop on _TelaHistoricoState {
  Widget _corpoDesktop(BuildContext context) {
    final dia = _diaAberto ?? DateTime.now();
    return DoisPaineis(
      lateralADireita: true,
      larguraLateral: 340,
      principal: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _resumos(),
          const SizedBox(height: 24),
          const Text('Dias estudados. Clique num dia para ver os detalhes.'),
          const SizedBox(height: 12),
          Align(alignment: Alignment.centerLeft, child: _construirHeatmap()),
        ],
      ),
      lateral: ListView(
        padding: const EdgeInsets.all(20),
        children: _detalheDoDia(context, dia),
      ),
    );
  }
}

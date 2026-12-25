part of 'tela_cronograma.dart';

/// Cronograma no computador: a semana inteira em sete colunas.
extension _CronogramaDesktop on _TelaCronogramaState {
  Widget _construirDesktop(BuildContext context) {
    final total = _dias.fold<double>(0, (a, d) => a + d.horas);
    final borda = Theme.of(context).colorScheme.outlineVariant;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cronograma Inteligente'),
        actions: [
          TextButton.icon(
            onPressed: _abrirConfiguracao,
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            icon: const Icon(Icons.tune),
            label: const Text('Configurar horas'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : _materias.isEmpty
          ? const Center(
              child: Text(
                'Cadastre matérias neste concurso para gerar o cronograma.',
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    'Distribuição baseada em progresso e desempenho em '
                    'questões: ${total.toStringAsFixed(1)}h por semana.',
                  ),
                ),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final dia in _dias)
                        Expanded(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border(
                                top: BorderSide(color: borda),
                                right: BorderSide(color: borda),
                              ),
                            ),
                            child: ListView(
                              padding: const EdgeInsets.all(6),
                              children: [
                                Text(
                                  '${dia.rotulo} · ${dia.horas}h',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                for (final a
                                    in _grade[dia.chave] ?? <_AlocacaoDia>[])
                                  _bloco(a),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _bloco(_AlocacaoDia a) {
    final peso = ((_pesos[a.materiaId] ?? 0) * 100).round();
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: Tooltip(
        message: '$peso% do foco da semana. Clique para estudar.',
        child: InkWell(
          onTap: () => _abrirCronometroPara(a.materiaId),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.materiaNome,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                Text('${a.horas}h', style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

part of 'tela_simulados.dart';

/// Simulados no computador: tabela à esquerda, detalhes do escolhido à direita.
extension _SimuladosDesktop on _TelaSimuladosState {
  Widget _construirDesktop(BuildContext context) {
    final aberto =
        _simulados.where((s) => s.id == _abertoId).firstOrNull ??
        _simulados.firstOrNull;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Simulados'),
        actions: [
          TextButton.icon(
            onPressed: _fazerCronometrado,
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            icon: const Icon(Icons.timer_outlined),
            label: const Text('Simulado cronometrado'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: FilledButton.icon(
              onPressed: () => _abrirFormulario(),
              icon: const Icon(Icons.add),
              label: const Text('Registrar simulado'),
            ),
          ),
        ],
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : aberto == null
          ? const Center(child: Text('Nenhum simulado registrado ainda.'))
          : DoisPaineis(
              lateralADireita: true,
              larguraLateral: 380,
              principal: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    'Média geral: ${_fmtNota(_mediaGeral)}% em '
                    '${_simulados.length} simulado(s)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: DataTable(
                      showCheckboxColumn: false,
                      columns: const [
                        DataColumn(label: Text('Simulado')),
                        DataColumn(label: Text('Data')),
                        DataColumn(label: Text('Nota'), numeric: true),
                      ],
                      rows: [
                        for (final s in _simulados)
                          DataRow(
                            selected: s.id == aberto.id,
                            onSelectChanged: (_) =>
                                _atualizar(() => _abertoId = s.id),
                            cells: [
                              DataCell(
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 260,
                                  ),
                                  child: Text(
                                    s.nome,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              DataCell(Text(_fmtData(s.criadoEm))),
                              DataCell(
                                Text(
                                  '${_fmtNota(s.notaGeral)}%',
                                  style: TextStyle(
                                    color: _corNota(s.notaGeral),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              lateral: SingleChildScrollView(
                key: ValueKey(aberto.id),
                padding: const EdgeInsets.all(20),
                child: _detalhes(aberto),
              ),
            ),
    );
  }
}

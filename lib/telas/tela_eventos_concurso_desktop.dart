part of 'tela_eventos_concurso.dart';

/// Eventos no computador: tabela de prazos.
extension _EventosDesktop on _TelaEventosConcursoState {
  Widget _tabelaDesktop(BuildContext context, DateTime hoje) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          child: DataTable(
            showCheckboxColumn: false,
            columns: const [
              DataColumn(label: Text('Feito')),
              DataColumn(label: Text('Evento')),
              DataColumn(label: Text('Data')),
              DataColumn(label: Text('Tipo')),
              DataColumn(label: Text('')),
            ],
            rows: [
              for (final e in _eventos)
                DataRow(
                  onSelectChanged: (_) => _editar(e),
                  cells: [
                    DataCell(
                      Checkbox(
                        value: e.concluido,
                        onChanged: (v) => _concluir(e, v ?? false),
                      ),
                    ),
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 360),
                        child: Text(e.titulo, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    DataCell(
                      Text(
                        '${_br(e.data)}${e.hora == null ? '' : ' ${e.hora}'}',
                        style: TextStyle(
                          color: !e.concluido && e.data.isBefore(hoje)
                              ? context.cores.erro
                              : null,
                        ),
                      ),
                    ),
                    DataCell(Text(e.tipo.rotulo)),
                    DataCell(
                      IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'Remover',
                        onPressed: () => _remover(e),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

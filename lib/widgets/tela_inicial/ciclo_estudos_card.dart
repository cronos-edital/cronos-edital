import 'package:flutter/material.dart';

import '../../servicos/ciclo_estudos_service.dart';

/// Card do ciclo de estudos automático do dia (issue #32), inspirado na
/// metodologia de Ciclo de Estudos usada por Estudaqui e EstudosAPP.
class CicloEstudosCard extends StatelessWidget {
  final List<BlocoCiclo> blocos;
  final int minutosDisponiveisPorDia;
  final ValueChanged<String> onEstudar;
  final ValueChanged<int> onAjustarMinutos;

  const CicloEstudosCard({
    super.key,
    required this.blocos,
    required this.minutosDisponiveisPorDia,
    required this.onEstudar,
    required this.onAjustarMinutos,
  });

  void _abrirAjusteMinutos(BuildContext context) {
    final controlador = TextEditingController(
      text: minutosDisponiveisPorDia.toString(),
    );
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Minutos disponíveis por dia'),
        content: TextField(
          controller: controlador,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(suffixText: 'min'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () {
              final minutos = int.tryParse(controlador.text.trim());
              Navigator.of(dialogContext).pop();
              if (minutos != null && minutos > 0) {
                onAjustarMinutos(minutos);
              }
            },
            child: const Text('Regenerar ciclo'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 16),
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'CICLO DE ESTUDOS DE HOJE',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => _abrirAjusteMinutos(context),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Row(
                      children: [
                        Text(
                          '$minutosDisponiveisPorDia min/dia',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.tune, size: 14, color: Colors.grey),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (blocos.isEmpty)
              const Text(
                'Cadastre matérias no seu edital para gerar o ciclo de estudos automático.',
                style: TextStyle(fontSize: 13),
              )
            else
              ...blocos.map(
                (bloco) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          bloco.nomeMateria,
                          style: const TextStyle(fontSize: 13),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '${bloco.minutos} min',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () => onEstudar(bloco.materiaId),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          minimumSize: Size.zero,
                        ),
                        child: const Text(
                          'Estudar',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

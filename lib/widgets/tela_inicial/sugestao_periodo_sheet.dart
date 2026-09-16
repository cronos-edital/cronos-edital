import 'package:flutter/material.dart';
import '../../servicos/recordes_pessoais_service.dart';

class SugestaoPeriodoSheet extends StatefulWidget {
  final ({String unidade, int quantidade}) inicial;

  const SugestaoPeriodoSheet({super.key, required this.inicial});

  static Future<bool?> show(BuildContext context) async {
    final inicial = await RecordesPessoaisService.obterPeriodoConfigurado();
    if (!context.mounted) return null;
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SugestaoPeriodoSheet(inicial: inicial),
    );
  }

  @override
  State<SugestaoPeriodoSheet> createState() => _SugestaoPeriodoSheetState();
}

class _SugestaoPeriodoSheetState extends State<SugestaoPeriodoSheet> {
  late String unidade = widget.inicial.unidade;
  late int quantidade = widget.inicial.quantidade;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Período do padrão',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            const Text(
              'Em que ciclo o app deve procurar repetições de matéria? (Ex.: a cada 7 dias = mesma matéria no mesmo dia da semana.)',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
            const SizedBox(height: 16),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'dias', label: Text('Dias')),
                ButtonSegment(value: 'semanas', label: Text('Semanas')),
              ],
              selected: {unidade},
              onSelectionChanged: (novo) =>
                  setState(() => unidade = novo.first),
              showSelectedIcon: false,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Text('A cada', style: TextStyle(fontSize: 13)),
                const SizedBox(width: 12),
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: quantidade > 1
                      ? () => setState(() => quantidade--)
                      : null,
                ),
                SizedBox(
                  width: 32,
                  child: Text(
                    '$quantidade',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: quantidade < 30
                      ? () => setState(() => quantidade++)
                      : null,
                ),
                const SizedBox(width: 4),
                Text(
                  unidade == 'dias'
                      ? (quantidade == 1 ? 'dia' : 'dias')
                      : (quantidade == 1 ? 'semana' : 'semanas'),
                  style: const TextStyle(fontSize: 13),
                ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  await RecordesPessoaisService.salvarPeriodoConfigurado(
                    unidade: unidade,
                    quantidade: quantidade,
                  );
                  if (context.mounted) Navigator.pop(context, true);
                },
                child: const Text('Salvar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

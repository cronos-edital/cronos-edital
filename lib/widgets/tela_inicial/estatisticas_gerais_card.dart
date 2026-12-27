import '../../app_theme.dart';
import 'package:flutter/material.dart';
import '../../utils/tempo_utils.dart';

class EstatisticasGeraisCard extends StatelessWidget {
  final int totalSegundos;
  final int totalQuestoes;
  final int totalAcertos;
  final int totalConcursos;

  const EstatisticasGeraisCard({
    super.key,
    required this.totalSegundos,
    required this.totalQuestoes,
    required this.totalAcertos,
    required this.totalConcursos,
  });

  @override
  Widget build(BuildContext context) {
    final tempoDisplay = TempoUtils.formatarDuracao(
      totalSegundos,
      valorZero: '0h',
    );
    final questoesDisplay = totalQuestoes.toString();
    final taxaDisplay = totalQuestoes > 0
        ? '${((totalAcertos / totalQuestoes) * 100).toStringAsFixed(0)}%'
        : '-';

    return Card(
      elevation: 0,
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
            const Text(
              'ESTATÍSTICAS GERAIS',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: Colors.grey,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _ItemEstatistica(
                  valor: tempoDisplay,
                  rotulo: 'Horas totais',
                  cor: context.cores.marca,
                ),
                _ItemEstatistica(
                  valor: questoesDisplay,
                  rotulo: 'Questões resolvidas',
                  cor: context.cores.alerta,
                ),
                _ItemEstatistica(
                  valor: taxaDisplay,
                  rotulo: 'Taxa média de acertos',
                  cor: context.cores.sucesso,
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Divider(height: 1),
            ),
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? Colors.white.withValues(alpha: 0.04)
                          : Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Theme.of(context).dividerColor),
                    ),
                    child: Column(
                      children: [
                        Text(
                          '-',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: context.cores.sucesso,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Último Simulado',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'média geral: -',
                          style: TextStyle(fontSize: 9, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _ItemEstatistica(
                    valor: totalConcursos.toString(),
                    rotulo: 'Concursos realizados',
                    cor: context.cores.marca,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ItemEstatistica extends StatelessWidget {
  final String valor;
  final String rotulo;
  final Color cor;

  const _ItemEstatistica({
    required this.valor,
    required this.rotulo,
    required this.cor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          valor,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: cor,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          rotulo,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 9,
            color: Colors.grey,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

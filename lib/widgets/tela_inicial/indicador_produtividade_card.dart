import '../../app_theme.dart';
import 'package:flutter/material.dart';

import '../../servicos/indicador_produtividade_service.dart';
import '../../utils/tempo_utils.dart';

/// Card com o período do dia em que o usuário mais estuda, derivado 100%
/// local do histórico de sessões (issue #30). Mostra um estado vazio claro
/// em vez de gráfico zerado quando ainda não há dados suficientes.
class IndicadorProdutividadeCard extends StatelessWidget {
  final IndicadorProdutividade? indicador;

  const IndicadorProdutividadeCard({super.key, required this.indicador});

  @override
  Widget build(BuildContext context) {
    final dado = indicador;

    return Card(
      elevation: 0,
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: context.cores.marca.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(Icons.insights_outlined, color: context.cores.marca),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'SEU MELHOR HORÁRIO',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (dado == null)
                    const Text(
                      'Estude algumas vezes para descobrir em qual período você rende mais.',
                      style: TextStyle(fontSize: 13),
                    )
                  else
                    Text(
                      '${dado.periodo.rotulo} é quando você mais estuda: '
                      '${TempoUtils.formatarDuracao(dado.totalSegundos, valorZero: '0h')} '
                      'em ${dado.totalSessoes} sessão(ões).',
                      style: const TextStyle(fontSize: 13),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

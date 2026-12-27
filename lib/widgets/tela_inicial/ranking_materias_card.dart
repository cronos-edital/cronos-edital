import '../../app_theme.dart';
import 'package:flutter/material.dart';
import '../../servicos/ranking_materias_service.dart';
import '../../utils/tempo_utils.dart';

class RankingMateriasCard extends StatelessWidget {
  final List<RankingMateria> ranking;

  const RankingMateriasCard({super.key, required this.ranking});

  @override
  Widget build(BuildContext context) {
    if (ranking.isEmpty) return const SizedBox.shrink();

    final maiorTempo = ranking.first.segundos;
    const medalhas = ['🥇', '🥈', '🥉', '4º', '5º'];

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
                Icon(
                  Icons.emoji_events_outlined,
                  size: 16,
                  color: context.cores.destaque,
                ),
                SizedBox(width: 6),
                Text(
                  'MATÉRIAS MAIS ESTUDADAS',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ...List.generate(ranking.length, (index) {
              final item = ranking[index];
              final proporcao = maiorTempo > 0
                  ? item.segundos / maiorTempo
                  : 0.0;
              final medalha = index < medalhas.length
                  ? medalhas[index]
                  : '${index + 1}º';

              return Padding(
                padding: EdgeInsets.only(
                  bottom: index == ranking.length - 1 ? 0 : 12,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 28,
                      child: Text(
                        medalha,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  item.nome,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                TempoUtils.formatarDuracao(
                                  item.segundos,
                                  valorZero: '0h',
                                ),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: context.cores.marca,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(
                              value: proporcao,
                              minHeight: 5,
                              backgroundColor: Theme.of(context).dividerColor,
                              color: context.cores.destaque,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.concursoNome,
                            style: const TextStyle(
                              fontSize: 9,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

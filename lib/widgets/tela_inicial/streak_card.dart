import '../../app_theme.dart';
import 'package:flutter/material.dart';
import '../../servicos/streak_service.dart';

class StreakCard extends StatelessWidget {
  final StreakInfo? streak;
  final VoidCallback onTap;
  final int xpTotal;

  const StreakCard({
    super.key,
    required this.streak,
    required this.onTap,
    required this.xpTotal,
  });

  @override
  Widget build(BuildContext context) {
    final info = streak;
    if (info == null) return const SizedBox.shrink();

    final onSurface = Theme.of(context).colorScheme.onSurface;
    final corFogo = info.diasSeguidos > 0 ? context.cores.alerta : Colors.grey;
    final noRecorde =
        info.diasSeguidos > 0 && info.diasSeguidos >= info.recorde;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          gradient: info.diasSeguidos > 0
              ? LinearGradient(
                  colors: [
                    context.cores.alerta.withValues(alpha: 0.12),
                    context.cores.alerta.withValues(alpha: 0.04),
                  ],
                )
              : null,
          color: info.diasSeguidos > 0 ? null : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: info.diasSeguidos > 0
                ? context.cores.alerta.withValues(alpha: 0.25)
                : Theme.of(context).dividerColor,
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.local_fire_department, color: corFogo, size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        info.diasSeguidos > 0
                            ? '${info.diasSeguidos} dia(s) seguidos'
                            : 'Comece sua sequência hoje',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: onSurface,
                        ),
                      ),
                      if (noRecorde) ...[
                        const SizedBox(width: 6),
                        const Text('🏆', style: TextStyle(fontSize: 13)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    info.estudouHoje
                        ? 'Você já estudou hoje — sequência garantida!'
                        : 'Estude hoje para manter sua sequência viva.',
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                  if (!noRecorde && info.recorde > 0) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Seu recorde: ${info.recorde} dia(s)',
                      style: const TextStyle(fontSize: 10, color: Colors.grey),
                    ),
                  ],
                  if (xpTotal > 0) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.star,
                          size: 13,
                          color: context.cores.destaque,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '$xpTotal XP',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: context.cores.destaque,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Tooltip(
                  message:
                      '${info.congelamentosDisponiveis} congelamento(s) disponível(is)\nProtegem sua sequência se você faltar um dia.',
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.ac_unit, size: 18, color: context.cores.marca),
                      const SizedBox(height: 2),
                      Text(
                        '${info.congelamentosDisponiveis}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: context.cores.marca,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                const Icon(
                  Icons.calendar_month_outlined,
                  size: 14,
                  color: Colors.grey,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

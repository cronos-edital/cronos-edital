import 'package:flutter/material.dart';

import '../../app_theme.dart';
import '../../servicos/recordes_pessoais_service.dart';
import '../../servicos/streak_service.dart';

/// Topo do Inicio: o que fazer agora. Fundo de marca (30%) e uma unica acao
/// em destaque dourado (10%).
class CartaoHoje extends StatelessWidget {
  const CartaoHoje({
    super.key,
    required this.streak,
    required this.sugestao,
    required this.onEstudar,
    this.onAbrirStreak,
  });

  final StreakInfo? streak;
  final SugestaoPreditiva? sugestao;

  /// Abre o cronometro; [materiaId] vem da sugestao, quando houver.
  final ValueChanged<String?> onEstudar;
  final VoidCallback? onAbrirStreak;

  @override
  Widget build(BuildContext context) {
    final cores = context.cores;
    final dias = streak?.diasSeguidos ?? 0;
    final materia = sugestao?.materiaNome;
    final estiloClaro = TextStyle(
      color: cores.onCabecalho.withValues(alpha: 0.85),
      fontSize: 13,
    );

    return Semantics(
      container: true,
      label: 'Hoje',
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 20),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: cores.cabecalho,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'HOJE',
                  style: TextStyle(
                    color: cores.onCabecalho,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
                const Spacer(),
                if (dias > 0)
                  InkWell(
                    onTap: onAbrirStreak,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.local_fire_department,
                            size: 18,
                            color: cores.destaque,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '$dias ${dias == 1 ? 'dia' : 'dias'}',
                            style: TextStyle(
                              color: cores.onCabecalho,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              streak?.estudouHoje == true
                  ? 'Meta de presença do dia cumprida'
                  : 'Você ainda não estudou hoje',
              style: TextStyle(
                color: cores.onCabecalho,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (materia != null) ...[
              const SizedBox(height: 4),
              Text('Sugestão: $materia', style: estiloClaro),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => onEstudar(sugestao?.materiaId),
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(
                  materia == null ? 'Estudar agora' : 'Estudar $materia',
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: cores.destaque,
                  foregroundColor: cores.onDestaque,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  textStyle: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

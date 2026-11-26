import 'package:flutter/material.dart';

import '../../app_theme.dart';
import '../../servicos/premium_gate.dart';
import '../paywall_sheet.dart';

/// Indicador reativo do plano atual.
class SeloPlano extends StatelessWidget {
  const SeloPlano({super.key, this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: PremiumGate.instance.premiumNotifier,
      builder: (context, isPremium, _) {
        // O selo fica sobre a barra azul, nos dois temas.
        final color = isPremium ? Colors.amber.shade700 : AppBrand.slate;
        final label = isPremium ? 'Premium' : 'Free';
        final icon = isPremium
            ? Icons.workspace_premium_outlined
            : Icons.person_outline;

        return Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Tooltip(
            message: isPremium ? 'Plano Premium ativo' : 'Conhecer Premium',
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: isPremium
                    ? null
                    : onTap ?? () => PaywallSheet.show(context),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 14, color: color),
                      const SizedBox(width: 4),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

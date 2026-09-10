import 'package:flutter/material.dart';
import '../../servicos/licenca_service.dart';

class SeloLicenca extends StatelessWidget {
  final InfoLicenca? info;

  const SeloLicenca({super.key, required this.info});

  @override
  Widget build(BuildContext context) {
    final licenca = info;
    if (licenca == null) return const SizedBox.shrink();

    if (licenca.vitalicia) {
      return const Padding(
        padding: EdgeInsets.only(right: 4),
        child: Tooltip(
          message: 'Licença vitalícia',
          child: Icon(Icons.all_inclusive, size: 18, color: Colors.amber),
        ),
      );
    }

    final dias = licenca.diasRestantes ?? 0;
    final corAviso = dias <= 7
        ? Colors.red
        : (dias <= 30 ? Colors.orange : Colors.grey);

    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Tooltip(
        message: 'Licença expira em $dias dia(s)',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: corAviso.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.timer_outlined, size: 13, color: corAviso),
              const SizedBox(width: 4),
              Text(
                '${dias}d',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: corAviso,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

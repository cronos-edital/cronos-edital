import '../../app_theme.dart';
import 'package:flutter/material.dart';
import '../../servicos/recordes_pessoais_service.dart';

class SugestaoCard extends StatelessWidget {
  final SugestaoPreditiva? sugestao;
  final VoidCallback onConfigurar;
  final ValueChanged<String> onEstudar;

  const SugestaoCard({
    super.key,
    required this.sugestao,
    required this.onConfigurar,
    required this.onEstudar,
  });

  @override
  Widget build(BuildContext context) {
    final item = sugestao;
    if (item == null) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: context.cores.marca.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.cores.marca.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Text('🔮', style: TextStyle(fontSize: 22)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Hora de manter o ritmo?',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: onConfigurar,
                      borderRadius: BorderRadius.circular(12),
                      child: const Padding(
                        padding: EdgeInsets.all(2),
                        child: Icon(Icons.tune, size: 16, color: Colors.grey),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  item.mensagem,
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: () => onEstudar(item.materiaId),
            style: ElevatedButton.styleFrom(
              backgroundColor: context.cores.marca,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              minimumSize: Size.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text(
              'Estudar',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}

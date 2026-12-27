import '../../app_theme.dart';
import 'package:flutter/material.dart';
import '../../servicos/recordes_pessoais_service.dart';

class DestaquesCard extends StatelessWidget {
  final List<RecordePessoal> destaques;

  const DestaquesCard({super.key, required this.destaques});

  @override
  Widget build(BuildContext context) {
    if (destaques.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: destaques.map((destaque) {
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: context.cores.destaque.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: context.cores.destaque.withValues(alpha: 0.3),
            ),
          ),
          child: Row(
            children: [
              Text(destaque.emoji, style: const TextStyle(fontSize: 22)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      destaque.titulo,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      destaque.subtitulo,
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

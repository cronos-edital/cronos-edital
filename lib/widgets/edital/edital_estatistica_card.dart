import 'package:flutter/material.dart';

class EditalEstatisticaCard extends StatelessWidget {
  final String valor;
  final String subtitulo;
  final String titulo;
  final IconData icone;
  final Color corIcone;

  const EditalEstatisticaCard({
    super.key,
    required this.valor,
    required this.subtitulo,
    required this.titulo,
    required this.icone,
    required this.corIcone,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).dividerColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(icone, color: corIcone, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  valor,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            titulo,
            style: const TextStyle(fontSize: 10, color: Colors.grey, fontWeight: FontWeight.bold),
          ),
          if (subtitulo.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(subtitulo, style: const TextStyle(fontSize: 9, color: Colors.grey)),
          ],
        ],
      ),
    );
  }
}

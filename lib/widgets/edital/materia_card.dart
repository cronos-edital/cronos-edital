import 'package:flutter/material.dart';
import '../../utils/tempo_utils.dart';

class MateriaCard extends StatelessWidget {
  final Map<String, dynamic> materia;
  final VoidCallback onAbrir;
  final VoidCallback onEstudar;

  const MateriaCard({
    super.key,
    required this.materia,
    required this.onAbrir,
    required this.onEstudar,
  });

  @override
  Widget build(BuildContext context) {
    final nomeMateria =
        materia['nome'] ?? materia['titulo'] ?? 'Matéria sem nome';
    final vinculada = materia['origemMateriaId'] != null;
    final segundos = materia['_segundos'] ?? 0;
    final resolvidas = materia['_resolvidas'] ?? 0;
    final acertos = materia['_acertos'] ?? 0;
    final topicosConcluidos = materia['_topicosConcluidos'] ?? 0;
    final topicosTotal = materia['_topicosTotal'] ?? 0;

    final tempo = TempoUtils.formatarDuracao(segundos);
    final acertosStr = resolvidas > 0
        ? '${((acertos / resolvidas) * 100).toStringAsFixed(0)}%'
        : '—';
    final progresso = topicosTotal > 0
        ? topicosConcluidos / topicosTotal
        : 0.0;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
      elevation: 0,
      color: Theme.of(context).cardColor,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onAbrir,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            nomeMateria.toString(),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                        ),
                        if (vinculada) ...[
                          const SizedBox(width: 6),
                          Tooltip(
                            message: 'Matéria vinculada de outro edital',
                            child: Icon(
                              Icons.link,
                              size: 13,
                              color: Colors.blueAccent.withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _MiniDado(label: 'TEMPO', valor: tempo),
                        const SizedBox(width: 16),
                        _MiniDado(
                          label: 'QUESTÕES',
                          valor: resolvidas > 0 ? resolvidas.toString() : '—',
                        ),
                        const SizedBox(width: 16),
                        _MiniDado(label: 'ACERTOS', valor: acertosStr),
                      ],
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    icon: const Icon(Icons.play_circle_fill, color: Color(0xFF27ae60), size: 26),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    tooltip: 'Iniciar estudo desta matéria',
                    onPressed: onEstudar,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$topicosConcluidos/$topicosTotal',
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    width: 60,
                    child: LinearProgressIndicator(
                      value: progresso,
                      backgroundColor: Theme.of(context).dividerColor,
                      color: Colors.blue,
                      minHeight: 4,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniDado extends StatelessWidget {
  final String label;
  final String valor;

  const _MiniDado({required this.label, required this.valor});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 8, color: Colors.grey, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 2),
        Text(valor, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

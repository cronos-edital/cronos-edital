import '../../app_theme.dart';
import 'package:flutter/material.dart';
import '../../domain/models/materia_resumo.dart';
import '../../utils/tempo_utils.dart';

class MateriaCard extends StatelessWidget {
  final MateriaResumo materia;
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
    final tempo = TempoUtils.formatarDuracao(materia.segundos);
    final acertosStr = materia.resolvidas > 0
        ? '${((materia.acertos / materia.resolvidas) * 100).toStringAsFixed(0)}%'
        : '—';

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
                            materia.nome,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        if (materia.vinculada) ...[
                          const SizedBox(width: 6),
                          Tooltip(
                            message:
                                'Unida à mesma matéria de outro edital: tempo e progresso são compartilhados',
                            child: Icon(
                              Icons.link,
                              size: 13,
                              color: context.cores.marca.withValues(alpha: 0.7),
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
                          valor: materia.resolvidas > 0
                              ? materia.resolvidas.toString()
                              : '—',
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
                    icon: Icon(
                      Icons.play_circle_fill,
                      color: context.cores.sucesso,
                      size: 26,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    tooltip: 'Iniciar estudo desta matéria',
                    onPressed: onEstudar,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${materia.topicosConcluidos}/${materia.topicosTotal}',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    width: 60,
                    child: LinearProgressIndicator(
                      value: materia.progressoTopicos,
                      backgroundColor: Theme.of(context).dividerColor,
                      color: context.cores.marca,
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
          style: const TextStyle(
            fontSize: 8,
            color: Colors.grey,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          valor,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

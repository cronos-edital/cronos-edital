import '../../app_theme.dart';
import 'package:flutter/material.dart';

import '../../agenda/planejamento_reverso.dart';
import '../../controllers/tela_inicial_controller.dart';
import '../../db/app_storage.dart';
import '../../log_utils.dart';

/// Carrega o planejamento reverso de um concurso a partir do armazenamento.
Future<PlanejamentoReverso> carregarPlanejamentoReverso(
  Map<String, dynamic> concurso,
) async {
  final s = await AppStorage.getInstance();
  Future<List<Map<String, dynamic>>> ler(String k) async {
    try {
      return (await s.lerListaJsonProtegida(
        k,
        origem: 'planejamento',
      )).whereType<Map>().map(Map<String, dynamic>.from).toList();
    } catch (e) {
      logErroTratado('carregarPlanejamentoReverso[$k]', e);
      return [];
    }
  }

  return calcularPlanejamentoReverso(
    concurso: concurso,
    materias: await ler('ct_materias'),
    topicos: await ler('ct_topicos'),
    sessoes: await ler('ct_sessoes'),
  );
}

/// Card do planejamento reverso (issue #64): ritmo necessário x real.
class PlanejamentoReversoCard extends StatelessWidget {
  const PlanejamentoReversoCard({
    super.key,
    required this.plano,
    this.titulo,
    this.onAjustado,
  });

  final PlanejamentoReverso plano;
  final String? titulo;
  final VoidCallback? onAjustado;

  Color _cor(BuildContext context) {
    switch (plano.status) {
      case StatusRitmo.atrasado:
        return context.cores.erro;
      case StatusRitmo.noRitmo:
        return context.cores.marca;
      case StatusRitmo.folgado:
      case StatusRitmo.concluido:
        return context.cores.sucesso;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cor = _cor(context);
    final calculado =
        plano.status == StatusRitmo.atrasado ||
        plano.status == StatusRitmo.noRitmo ||
        plano.status == StatusRitmo.folgado;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: cor.withValues(alpha: 0.5)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.flag_outlined, color: cor, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    titulo ?? 'Planejamento até a prova',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                if (plano.dataProva != null && plano.diasAteProva > 0)
                  Text(
                    'D-${plano.diasAteProva}',
                    style: TextStyle(color: cor, fontWeight: FontWeight.bold),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(plano.resumo),
            if (calculado) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 16,
                runSpacing: 4,
                children: [
                  _metrica(
                    'Tópicos restantes',
                    '${plano.topicosRestantes}/${plano.topicosTotal}',
                  ),
                  _metrica(
                    'Horas restantes',
                    plano.horasRestantes.toStringAsFixed(0),
                  ),
                  _metrica(
                    'Necessário',
                    '${plano.horasSemanaNecessarias.toStringAsFixed(1)} h/sem',
                  ),
                  _metrica(
                    'Seu ritmo (4 sem.)',
                    '${plano.horasSemanaReais.toStringAsFixed(1)} h/sem',
                  ),
                ],
              ),
              if (plano.status == StatusRitmo.atrasado) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.tune, size: 16),
                  label: Text(
                    'Ajustar ciclo para ${plano.minutosDiaSugeridos} min/dia',
                  ),
                  onPressed: () async {
                    await TelaInicialController.atualizarMinutosCicloEstudos(
                      plano.minutosDiaSugeridos.clamp(15, 960),
                    );
                    onAjustado?.call();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Ciclo de estudos ajustado para '
                            '${plano.minutosDiaSugeridos} min/dia.',
                          ),
                        ),
                      );
                    }
                  },
                ),
              ],
              const SizedBox(height: 4),
              Text(
                'Estimativa: ${plano.horasPorTopico.toStringAsFixed(1)} h por '
                'tópico (média dos seus tópicos estudados ou 2 h).',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _metrica(String rotulo, String valor) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(rotulo, style: const TextStyle(fontSize: 11, color: Colors.grey)),
      Text(valor, style: const TextStyle(fontWeight: FontWeight.w600)),
    ],
  );
}

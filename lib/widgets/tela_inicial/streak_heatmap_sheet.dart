import '../../app_theme.dart';
import 'package:flutter/material.dart';

class StreakHeatmapSheet extends StatelessWidget {
  final Map<String, int> dados;
  final int? diasSeguidos;
  final int? recorde;
  final int? congelamentosDisponiveis;

  const StreakHeatmapSheet({
    super.key,
    required this.dados,
    this.diasSeguidos,
    this.recorde,
    this.congelamentosDisponiveis,
  });

  static Future<void> show(
    BuildContext context, {
    required Map<String, int> dados,
    int? diasSeguidos,
    int? recorde,
    int? congelamentosDisponiveis,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => StreakHeatmapSheet(
        dados: dados,
        diasSeguidos: diasSeguidos,
        recorde: recorde,
        congelamentosDisponiveis: congelamentosDisponiveis,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final maxSegundos = dados.values.isEmpty
        ? 0
        : dados.values.reduce((a, b) => a > b ? a : b);
    final hoje = DateTime.now();
    final fimSemana = hoje.add(Duration(days: 7 - hoje.weekday));
    final inicio = fimSemana.subtract(const Duration(days: 12 * 7 - 1));
    final inicioSegunda = inicio.subtract(Duration(days: inicio.weekday - 1));
    String key(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final semanas = List.generate(
      12,
      (w) =>
          List.generate(7, (d) => inicioSegunda.add(Duration(days: w * 7 + d))),
    );
    const rotulosDias = ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'];

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Seu calendário de estudo',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            const Text(
              'Últimas 12 semanas — toda matéria, todo edital.',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
            const SizedBox(height: 16),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    children: List.generate(
                      7,
                      (i) => SizedBox(
                        height: 16,
                        width: 16,
                        child: Center(
                          child: Text(
                            rotulosDias[i],
                            style: const TextStyle(
                              fontSize: 8,
                              color: Colors.grey,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  ...semanas.map(
                    (semana) => Padding(
                      padding: const EdgeInsets.only(right: 3),
                      child: Column(
                        children: semana.map((dia) {
                          final dentroDoIntervalo = !dia.isAfter(hoje);
                          final segundos = dados[key(dia)] ?? 0;
                          final ratio = maxSegundos > 0
                              ? segundos / maxSegundos
                              : 0.0;
                          final cor = !dentroDoIntervalo
                              ? Colors.transparent
                              : segundos <= 0
                              ? (Theme.of(context).brightness == Brightness.dark
                                    ? Colors.white.withValues(alpha: 0.045)
                                    : Colors.black.withValues(alpha: 0.045))
                              : ratio >= 0.72
                              ? context.cores.alerta
                              : ratio >= 0.4
                              ? context.cores.alerta.withValues(alpha: 0.6)
                              : context.cores.alerta.withValues(alpha: 0.15);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: cor,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (diasSeguidos != null)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _Stat(valor: '$diasSeguidos', rotulo: 'Sequência atual'),
                  _Stat(valor: '$recorde', rotulo: 'Recorde'),
                  _Stat(
                    valor: '$congelamentosDisponiveis',
                    rotulo: 'Congelamentos',
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String valor;
  final String rotulo;
  const _Stat({required this.valor, required this.rotulo});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        valor,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
      Text(rotulo, style: const TextStyle(fontSize: 10, color: Colors.grey)),
    ],
  );
}

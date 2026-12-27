import '../../app_theme.dart';
import 'package:flutter/material.dart';
import '../../controllers/tela_inicial_controller.dart';

class TodosSimuladosSheet extends StatelessWidget {
  final SimuladosAgrupadosData dados;

  const TodosSimuladosSheet({super.key, required this.dados});

  static Future<void> show(
    BuildContext context, {
    required SimuladosAgrupadosData dados,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => TodosSimuladosSheet(dados: dados),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Todos os simulados',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Agrupados por edital',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 16),
            if (dados.concursoIdsOrdenados.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'Nenhum simulado cadastrado.',
                  style: TextStyle(color: Colors.grey),
                ),
              )
            else
              ...dados.concursoIdsOrdenados.map((concursoId) {
                final nomeEdital =
                    dados.concursosPorId[concursoId]?.nome ?? 'Edital';
                final simuladosDoEdital =
                    dados.simuladosPorConcurso[concursoId] ?? const [];

                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Theme.of(context).dividerColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nomeEdital,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...simuladosDoEdital.map((simulado) {
                        final nota = simulado.notaGeral;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: nota >= 70
                                      ? context.cores.sucesso.withValues(
                                          alpha: 0.15,
                                        )
                                      : nota >= 50
                                      ? context.cores.alerta.withValues(
                                          alpha: 0.15,
                                        )
                                      : context.cores.erro.withValues(
                                          alpha: 0.15,
                                        ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Center(
                                  child: Text(
                                    '${nota.round()}%',
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                      color: nota >= 70
                                          ? context.cores.sucesso
                                          : nota >= 50
                                          ? context.cores.alerta
                                          : context.cores.erro,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      simulado.nome,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _formatarData(simulado.criadoEm),
                                      style: const TextStyle(
                                        fontSize: 10,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  String _formatarData(DateTime data) =>
      '${data.day.toString().padLeft(2, '0')}/${data.month.toString().padLeft(2, '0')}/${data.year}';
}

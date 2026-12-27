import '../../app_theme.dart';
import 'package:flutter/material.dart';

import '../../servicos/metas_service.dart';
import '../../telas/tela_metas.dart';

/// Card de metas na tela inicial (issue #78).
class MetasCard extends StatefulWidget {
  const MetasCard({super.key, this.versao = 0, this.servico});

  /// Mude para forçar recarga (ex.: após uma sessão de estudo).
  final int versao;
  final MetasService? servico;

  @override
  State<MetasCard> createState() => _MetasCardState();
}

class _MetasCardState extends State<MetasCard> {
  late final MetasService _servico = widget.servico ?? MetasService();
  List<ProgressoMeta>? _progresso;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void didUpdateWidget(covariant MetasCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.versao != widget.versao) _carregar();
  }

  Future<void> _carregar() async {
    final p = await _servico.progressoAtual();
    if (mounted) setState(() => _progresso = p);
  }

  Future<void> _abrir() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const TelaMetas()),
    );
    await _carregar();
  }

  @override
  Widget build(BuildContext context) {
    final p = _progresso;
    if (p == null) return const SizedBox.shrink();
    final tema = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _abrir,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.emoji_events_outlined,
                    color: context.cores.destaque,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Metas',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  Icon(Icons.chevron_right, color: tema.hintColor),
                ],
              ),
              const SizedBox(height: 8),
              if (p.isEmpty)
                const Text(
                  'Defina metas diárias ou semanais de horas, questões e '
                  'flashcards. Cumprir as metas do dia também conta para a '
                  'sua sequência.',
                )
              else
                for (final item in p)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${item.meta.tipo.rotulo} '
                                '(${item.meta.periodo.rotulo})',
                              ),
                            ),
                            Text(
                              item.texto,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: item.cumprida
                                    ? context.cores.sucesso
                                    : null,
                              ),
                            ),
                            if (item.cumprida)
                              Padding(
                                padding: EdgeInsets.only(left: 4),
                                child: Icon(
                                  Icons.check_circle,
                                  color: context.cores.sucesso,
                                  size: 16,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        LinearProgressIndicator(
                          value: item.fracao,
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(4),
                          color: item.cumprida
                              ? context.cores.sucesso
                              : context.cores.destaque,
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

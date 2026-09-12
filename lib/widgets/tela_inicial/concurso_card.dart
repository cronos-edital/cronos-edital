import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../app_theme.dart';
import '../../log_utils.dart';
import '../../utils/tempo_utils.dart';

class ConcursoCard extends StatelessWidget {
  final Map<String, dynamic> concurso;
  final ValueChanged<bool> onAlternarEstatisticas;
  final VoidCallback onEditar;
  final VoidCallback onExcluir;
  final VoidCallback onAbrir;

  const ConcursoCard({
    super.key,
    required this.concurso,
    required this.onAlternarEstatisticas,
    required this.onEditar,
    required this.onExcluir,
    required this.onAbrir,
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final titulo = concurso['titulo'] ?? concurso['nome'] ?? 'Sem Título';
    final banca =
        concurso['banca'] ?? concurso['instituicao'] ?? 'Banca indefinida';
    final cargo = concurso['cargo'] ?? 'Cargo indefinido';
    final logoBase64 = (concurso['logoBase64'] ?? '').toString();

    final salarioCru = concurso['salario'];
    var salario = salarioCru != null && salarioCru.toString().trim().isNotEmpty
        ? salarioCru.toString()
        : 'R\$ -';
    if (!salario.contains('R\$') && salario != 'R\$ -') {
      salario = 'R\$ $salario';
    }

    var diasProva = '—';
    final dataProvaString =
        concurso['data_prova'] ?? concurso['dataProva'] ?? '';
    if (dataProvaString.toString().isNotEmpty) {
      try {
        var dataProva = DateTime.parse(dataProvaString.toString());
        var hoje = DateTime.now();
        hoje = DateTime(hoje.year, hoje.month, hoje.day);
        dataProva = DateTime(dataProva.year, dataProva.month, dataProva.day);
        final diferencaDias = dataProva.difference(hoje).inDays;
        diasProva = diferencaDias < 0 ? '0' : diferencaDias.toString();
      } catch (e) {
        logErroTratado('ConcursoCard[diasProva]', e);
      }
    }

    final segundos = concurso['_segundosCalculados'] ?? 0;
    final horas = segundos > 0 ? TempoUtils.formatarDuracao(segundos) : '-';
    final questoesNum = concurso['_questoesCalculadas'] ?? 0;
    final questoes = questoesNum > 0 ? questoesNum.toString() : '-';
    final acertosNum = concurso['_acertosCalculados'] ?? 0;
    final acertos = questoesNum > 0 ? '$acertosNum' : '-';

    final totalTopicos = concurso['total_topicos']?.toString() ?? '0';
    final topicosConcluidos = concurso['topicos_concluidos']?.toString() ?? '0';
    final tTotal = int.tryParse(totalTopicos) ?? 0;
    final tConc = int.tryParse(topicosConcluidos) ?? 0;
    final progresso = tTotal > 0 ? tConc / tTotal : 0.0;
    final progressoPercentual = '${(progresso * 100).toInt()}%';
    final isPreEdital = concurso['preEdital'] == true;
    final tituloPrazo = isPreEdital ? 'PRÉ-EDITAL' : 'DIAS PARA A PROVA';
    final corPrazo = isPreEdital ? esquema.secondary : esquema.primary;

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: esquema.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      color: tema.cardColor,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: tema.brightness == Brightness.dark
                    ? [AppBrand.navy, const Color(0xFF172554)]
                    : [const Color(0xFFEEF4FF), Colors.white],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _LogoConcurso(base64Str: logoBase64),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titulo.toString(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: tema.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        banca.toString(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tema.textTheme.bodySmall?.copyWith(
                          color: esquema.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        cargo.toString(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tema.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  constraints: const BoxConstraints(minWidth: 72),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: corPrazo.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      Text(
                        isPreEdital ? '✦' : diasProva,
                        style: tema.textTheme.titleLarge?.copyWith(
                          color: corPrazo,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        tituloPrazo,
                        textAlign: TextAlign.center,
                        style: tema.textTheme.labelSmall?.copyWith(
                          color: corPrazo,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.work_outline, size: 16, color: esquema.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        salario,
                        style: tema.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    _StatusChip(
                      label: isPreEdital ? 'Em preparação' : 'Em andamento',
                      color: isPreEdital ? esquema.secondary : esquema.tertiary,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _MiniEstatistica(valor: horas, rotulo: 'HORAS'),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _MiniEstatistica(
                        valor: questoes,
                        rotulo: 'QUESTÕES',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _MiniEstatistica(
                        valor: acertos,
                        rotulo: 'ACERTOS',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Progresso $progressoPercentual',
                      style: tema.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '$tConc de $tTotal tópicos',
                      style: tema.textTheme.labelSmall?.copyWith(
                        color: esquema.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: progresso,
                  backgroundColor: esquema.surfaceContainerHighest,
                  color: esquema.primary,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(8),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Incluir nas estatísticas gerais',
                        style: tema.textTheme.bodySmall,
                      ),
                    ),
                    SizedBox(
                      height: 32,
                      child: Switch(
                        value: concurso['contarEstatisticas'] != false,
                        onChanged: onAlternarEstatisticas,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onEditar,
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('Editar'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: onAbrir,
                        icon: const Icon(Icons.arrow_forward, size: 16),
                        label: const Text('Abrir edital'),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      onPressed: onExcluir,
                      tooltip: 'Excluir edital',
                      icon: Icon(Icons.delete_outline, color: esquema.error),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _LogoConcurso extends StatelessWidget {
  final String? base64Str;

  const _LogoConcurso({this.base64Str});

  @override
  Widget build(BuildContext context) {
    if (base64Str != null && base64Str!.contains('base64,')) {
      try {
        final pureBase64 = base64Str!.split('base64,')[1];
        final Uint8List bytes = base64Decode(pureBase64);
        return Image.memory(bytes, width: 60, height: 60, fit: BoxFit.contain);
      } catch (e) {
        logErroTratado('ConcursoCard._LogoConcurso', e);
      }
    }

    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Icon(Icons.account_balance, color: Colors.grey, size: 30),
    );
  }
}

class _MiniEstatistica extends StatelessWidget {
  final String valor;
  final String rotulo;

  const _MiniEstatistica({required this.valor, required this.rotulo});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Text(
            valor,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            rotulo,
            style: const TextStyle(
              fontSize: 9,
              color: Colors.grey,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

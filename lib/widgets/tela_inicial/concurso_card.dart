import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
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
    final titulo = concurso['titulo'] ?? concurso['nome'] ?? 'Sem Título';
    final banca = concurso['banca'] ?? concurso['instituicao'] ?? 'Banca indefinida';
    final cargo = concurso['cargo'] ?? 'Cargo indefinido';
    final logoBase64 = (concurso['logoBase64'] ?? '').toString();

    final salarioCru = concurso['salario'];
    var salario = salarioCru != null && salarioCru.toString().trim().isNotEmpty
        ? salarioCru.toString()
        : 'R\$ -';
    if (!salario.contains('R\$') && salario != 'R\$ -') salario = 'R\$ $salario';

    var diasProva = '-';
    final dataProvaString = concurso['data_prova'] ?? concurso['dataProva'] ?? '';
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
    final totalMaterias = concurso['total_materias']?.toString() ?? '0';
    final tTotal = int.tryParse(totalTopicos) ?? 0;
    final tConc = int.tryParse(topicosConcluidos) ?? 0;
    final progresso = tTotal > 0 ? tConc / tTotal : 0.0;
    final progressoPercentual = '${(progresso * 100).toInt()}%';

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
      color: Theme.of(context).cardColor,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _LogoConcurso(base64Str: logoBase64),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(titulo.toString(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      Text(banca.toString(), style: const TextStyle(fontSize: 11, color: Colors.grey)),
                      const SizedBox(height: 2),
                      Text(cargo.toString(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      Text(salario, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                      const SizedBox(height: 6),
                      const Row(
                        children: [
                          Icon(Icons.sports_martial_arts, size: 14, color: Colors.grey),
                          SizedBox(width: 4),
                          Text('FAIXA BRANCA', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey)),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  children: [
                    Text(diasProva, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.redAccent)),
                    const Text('DIAS P/\nPROVA', textAlign: TextAlign.center, style: TextStyle(fontSize: 9, color: Colors.grey, fontWeight: FontWeight.bold)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: _MiniEstatistica(valor: horas, rotulo: 'HORAS')),
                const SizedBox(width: 8),
                Expanded(child: _MiniEstatistica(valor: questoes, rotulo: 'QUESTÕES')),
                const SizedBox(width: 8),
                Expanded(child: _MiniEstatistica(valor: acertos, rotulo: 'ACERTOS')),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Progresso $tConc / $tTotal ($progressoPercentual)', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                Text('Matérias $totalMaterias  Tópicos $tTotal', style: const TextStyle(fontSize: 10, color: Colors.grey, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: progresso,
              backgroundColor: Theme.of(context).dividerColor,
              color: Theme.of(context).colorScheme.primary,
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Contar nas estatísticas gerais', style: TextStyle(fontSize: 12)),
                SizedBox(
                  height: 24,
                  child: Switch(
                    value: concurso['contarEstatisticas'] != false,
                    onChanged: onAlternarEstatisticas,
                    activeThumbColor: Colors.blueAccent,
                  ),
                ),
              ],
            ),
            const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider(height: 1)),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Último estudo: nenhum\nestudo', style: TextStyle(fontSize: 10, color: Colors.grey)),
                Row(
                  children: [
                    OutlinedButton(
                      onPressed: onEditar,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        minimumSize: const Size(0, 32),
                        side: BorderSide(color: Theme.of(context).dividerColor),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                      child: const Text('Editar', style: TextStyle(fontSize: 11)),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton(
                      onPressed: onExcluir,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        minimumSize: const Size(0, 32),
                        side: const BorderSide(color: Colors.redAccent),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                      child: const Text('Excluir', style: TextStyle(fontSize: 11, color: Colors.redAccent)),
                    ),
                    const SizedBox(width: 6),
                    TextButton(
                      onPressed: onAbrir,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        minimumSize: const Size(0, 32),
                      ),
                      child: const Text('Abrir →', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.blueAccent)),
                    ),
                  ],
                ),
              ],
            ),
          ],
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
      decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(8)),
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
          Text(valor, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(rotulo, style: const TextStyle(fontSize: 9, color: Colors.grey, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

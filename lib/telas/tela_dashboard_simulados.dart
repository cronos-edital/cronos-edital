import 'package:flutter/material.dart';
import 'package:tracker_editais/servicos/simulados_progresso_service.dart';

class TelaDashboardSimulados extends StatefulWidget {
  final Map<String, dynamic> concurso;

  const TelaDashboardSimulados({super.key, required this.concurso});

  @override
  State<TelaDashboardSimulados> createState() => _TelaDashboardSimuladosState();
}

class _TelaDashboardSimuladosState extends State<TelaDashboardSimulados> {
  late Future<EstatisticasSimulado> _futureEstatisticas;
  late Future<List<AnaliseMateria>> _futureAnalises;
  late Future<List<Recomendacao>> _futureRecomendacoes;
  late Future<List<SimuladoCompleto>> _futureSimulados;

  @override
  void initState() {
    super.initState();
    _carregarDados();
  }

  void _carregarDados() {
    final concursoId = widget.concurso['id'].toString();
    _futureEstatisticas = SimuladosProgressoService.obterEstatisticas(concursoId);
    _futureAnalises = SimuladosProgressoService.obterAnalisesPorMateria(concursoId);
    _futureRecomendacoes = SimuladosProgressoService.obterRecomendacoes(concursoId);
    _futureSimulados = SimuladosProgressoService.obterSimuladosPorConcurso(concursoId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Progresso de Simulados'),
        centerTitle: true,
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          setState(_carregarDados);
        },
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Card de Estatísticas Gerais
              FutureBuilder<EstatisticasSimulado>(
                future: _futureEstatisticas,
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const SizedBox(
                      height: 120,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }

                  final stats = snapshot.data!;
                  if (!stats.temDados) {
                    return _construirCardVazio();
                  }

                  return _construirCardEstatisticas(stats);
                },
              ),
              const SizedBox(height: 24),

              // Recomendações
              FutureBuilder<List<Recomendacao>>(
                future: _futureRecomendacoes,
                builder: (context, snapshot) {
                  if (!snapshot.hasData) return const SizedBox.shrink();

                  final recomendacoes = snapshot.data!;
                  if (recomendacoes.isEmpty) return const SizedBox.shrink();

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'RECOMENDAÇÕES',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey,
                          letterSpacing: 1,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ...recomendacoes
                          .take(3)
                          .map((rec) => _construirCardRecomendacao(rec)),
                      const SizedBox(height: 24),
                    ],
                  );
                },
              ),

              // Análise por Matéria
              const Text(
                'DESEMPENHO POR MATÉRIA',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 12),
              FutureBuilder<List<AnaliseMateria>>(
                future: _futureAnalises,
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final analises = snapshot.data!;
                  if (analises.isEmpty) {
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 48,
                              color: Colors.grey[400],
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Nenhuma análise disponível',
                              style: TextStyle(color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return Column(
                    children: analises
                        .map((analise) => _construirCardAnaliseMateria(analise))
                        .toList(),
                  );
                },
              ),
              const SizedBox(height: 24),

              // Histórico de Simulados
              const Text(
                'HISTÓRICO DE SIMULADOS',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 12),
              FutureBuilder<List<SimuladoCompleto>>(
                future: _futureSimulados,
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final simulados = snapshot.data!;
                  if (simulados.isEmpty) {
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          children: [
                            Icon(
                              Icons.assignment_outlined,
                              size: 48,
                              color: Colors.grey[400],
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Nenhum simulado cadastrado',
                              style: TextStyle(color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return Column(
                    children: simulados
                        .take(5)
                        .map((sim) => _construirCardSimulado(sim))
                        .toList(),
                  );
                },
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  /// Card com estatísticas gerais
  Widget _construirCardEstatisticas(EstatisticasSimulado stats) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'MÉDIA GERAL',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          '${stats.mediaGeral.toStringAsFixed(1)}%',
                          style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: Colors.blueAccent,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          stats.statusEmojis,
                          style: const TextStyle(fontSize: 24),
                        ),
                      ],
                    ),
                  ],
                ),
                Container(
                  width: 100,
                  height: 100,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [
                        Colors.blue.withOpacity(0.2),
                        Colors.purple.withOpacity(0.1),
                      ],
                    ),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '${stats.totalSimulados}',
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: Colors.blue,
                          ),
                        ),
                        const Text(
                          'simulados',
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Divider(),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _construirEstatisticaMini(
                  '🔝 Maior Nota',
                  '${stats.notaMaior.toStringAsFixed(1)}%',
                  Colors.green,
                ),
                _construirEstatisticaMini(
                  '📉 Menor Nota',
                  '${stats.notaMenor.toStringAsFixed(1)}%',
                  Colors.red,
                ),
                _construirEstatisticaMini(
                  '⏱️ Últimos 3',
                  '${stats.mediaUltimos3.toStringAsFixed(1)}%',
                  Colors.orange,
                ),
              ],
            ),
            const SizedBox(height: 16),
            _construirIndicadorTendencia(stats.tendencia),
          ],
        ),
      ),
    );
  }

  /// Mini estatística
  Widget _construirEstatisticaMini(String label, String valor, Color cor) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: Colors.grey),
        ),
        const SizedBox(height: 4),
        Text(
          valor,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: cor,
          ),
        ),
      ],
    );
  }

  /// Indicador de tendência
  Widget _construirIndicadorTendencia(TendenciaProgresso tendencia) {
    final (emoji, texto, cor) = switch (tendencia) {
      TendenciaProgresso.crescente => ('📈', 'Tendência crescente', Colors.green),
      TendenciaProgresso.decrescente => ('📉', 'Tendência decrescente', Colors.red),
      TendenciaProgresso.estavel => ('➡️', 'Tendência estável', Colors.orange),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: cor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: cor.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 18)),
          const SizedBox(width: 8),
          Text(
            texto,
            style: TextStyle(
              color: cor,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  /// Card de recomendação
  Widget _construirCardRecomendacao(Recomendacao rec) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: rec.corPrioridade.withOpacity(0.05),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              rec.titulo,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: rec.corPrioridade,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              rec.descricao,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  /// Card de análise de matéria
  Widget _construirCardAnaliseMateria(AnaliseMateria analise) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        analise.materiaNome,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        analise.status,
                        style: TextStyle(
                          fontSize: 12,
                          color: analise.statusCor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: analise.statusCor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${analise.media.toStringAsFixed(1)}%',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: analise.statusCor,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: analise.media / 100,
                minHeight: 6,
                backgroundColor: Colors.grey.shade300,
                color: analise.statusCor,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${analise.totalSimulados} simulado(s)',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
                Text(
                  'Var: ${analise.variacao.toStringAsFixed(1)}%',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Card de simulado no histórico
  Widget _construirCardSimulado(SimuladoCompleto sim) {
    final corNota = switch (sim.notaGeral) {
      >= 70 => Colors.green,
      >= 50 => Colors.orange,
      _ => Colors.red,
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            color: corNota.withOpacity(0.2),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Center(
            child: Text(
              '${sim.notaGeral.toStringAsFixed(0)}%',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: corNota,
                fontSize: 14,
              ),
            ),
          ),
        ),
        title: Text(
          sim.nome,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(sim.dataFormatada),
        trailing: sim.foiBem
            ? const Icon(Icons.check_circle, color: Colors.green)
            : const Icon(Icons.info, color: Colors.orange),
      ),
    );
  }

  /// Card vazio quando não há simulados
  Widget _construirCardVazio() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          children: [
            Icon(
              Icons.assignment_outlined,
              size: 64,
              color: Colors.grey[300],
            ),
            const SizedBox(height: 16),
            Text(
              'Nenhum simulado cadastrado',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Crie simulados para acompanhar seu progresso',
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[500],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

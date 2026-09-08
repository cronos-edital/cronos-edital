import 'dart:convert';
import 'package:flutter/material.dart';
import '../db/app_storage.dart';
import '../log_utils.dart';

class TelaHistorico extends StatefulWidget {
  final Map<String, dynamic> concurso;
  const TelaHistorico({super.key, required this.concurso});

  @override
  State<TelaHistorico> createState() => _TelaHistoricoState();
}

class _TelaHistoricoState extends State<TelaHistorico> {
  bool _carregando = true;
  List<Map<String, dynamic>> _sessoes = [];
  List<Map<String, dynamic>> _questoes = [];
  List<Map<String, dynamic>> _materias = [];

  // dataKey (yyyy-MM-dd) -> segundos totais naquele dia
  final Map<String, int> _segundosPorDia = {};
  int _maxSegundosDia = 0;
  final int _semanasExibidas = 20; // ~4-5 meses, rolável horizontalmente

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<List<Map<String, dynamic>>> _lerLista(
    AppStorage prefs,
    String chave,
  ) async {
    final json = prefs.getString(chave);
    if (json == null || json.isEmpty) return [];
    try {
      final d = jsonDecode(json);
      if (d is List) {
        return d
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (e) {
      // Coleção salva em formato antigo/corrompido: trata como vazia — o
      // histórico simplesmente fica sem essa fonte de dados.
      logErroTratado('TelaHistorico._lerLista', e);
    }
    return [];
  }

  Future<void> _carregar() async {
    setState(() => _carregando = true);
    final prefs = await AppStorage.getInstance();
    final idConcurso = widget.concurso['id'].toString();

    final todasSessoes = await _lerLista(prefs, 'ct_sessoes');
    final todasQuestoes = await _lerLista(prefs, 'ct_questoes');
    final todasMaterias = await _lerLista(prefs, 'ct_materias');

    final sessoes = todasSessoes
        .where((s) => (s['concursoId'] ?? '').toString() == idConcurso)
        .toList();
    final questoes = todasQuestoes
        .where((q) => (q['concursoId'] ?? '').toString() == idConcurso)
        .toList();
    final materias = todasMaterias.where((m) {
      final cid =
          (m['concursoId'] ?? m['concurso_id'] ?? m['id_concurso'] ?? '')
              .toString();
      return cid == idConcurso;
    }).toList();

    _segundosPorDia.clear();
    for (final s in sessoes) {
      final data = (s['data'] ?? '').toString();
      if (data.length < 10) continue;
      final key = data.substring(0, 10);
      final segundos =
          int.tryParse(s['duracaoSegundos']?.toString() ?? '0') ?? 0;
      _segundosPorDia[key] = (_segundosPorDia[key] ?? 0) + segundos;
    }
    _maxSegundosDia = _segundosPorDia.values.isEmpty
        ? 0
        : _segundosPorDia.values.reduce((a, b) => a > b ? a : b);

    setState(() {
      _sessoes = sessoes;
      _questoes = questoes;
      _materias = materias;
      _carregando = false;
    });
  }

  String _key(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _formatarTempo(int segundos) {
    if (segundos <= 0) return '0min';
    final minutos = segundos ~/ 60;
    if (minutos < 60) return '${minutos}min';
    final h = minutos ~/ 60;
    final m = minutos % 60;
    return m == 0 ? '${h}h' : '${h}h${m}min';
  }

  // ── Métricas de resumo ──
  int _segundosEntre(DateTime inicio, DateTime fim) {
    int total = 0;
    _segundosPorDia.forEach((key, seg) {
      final data = DateTime.tryParse(key);
      if (data != null && !data.isBefore(inicio) && !data.isAfter(fim)) {
        total += seg;
      }
    });
    return total;
  }

  int get _horasSemana {
    final hoje = DateTime.now();
    final inicioSemana = hoje.subtract(Duration(days: hoje.weekday - 1));
    return _segundosEntre(
      DateTime(inicioSemana.year, inicioSemana.month, inicioSemana.day),
      hoje,
    );
  }

  int get _horasMes {
    final hoje = DateTime.now();
    return _segundosEntre(DateTime(hoje.year, hoje.month, 1), hoje);
  }

  int get _streakAtual {
    int count = 0;
    var dia = DateTime.now();
    bool primeiraIteracao = true;
    while (true) {
      final key = _key(dia);
      if ((_segundosPorDia[key] ?? 0) > 0) {
        count++;
        dia = dia.subtract(const Duration(days: 1));
      } else if (primeiraIteracao) {
        // Hoje ainda pode estar zerado (dia em andamento) sem quebrar a
        // sequência que vem de ontem pra trás.
        dia = dia.subtract(const Duration(days: 1));
      } else {
        break;
      }
      primeiraIteracao = false;
    }
    return count;
  }

  Color _corIntensidade(
    int segundosNoDia,
    bool dentroDoIntervalo,
    ColorScheme scheme,
  ) {
    if (!dentroDoIntervalo) return Colors.transparent;
    if (segundosNoDia <= 0) {
      return scheme.brightness == Brightness.dark
          ? Colors.white.withValues(alpha: 0.045)
          : Colors.black.withValues(alpha: 0.045);
    }
    final ratio = _maxSegundosDia > 0 ? segundosNoDia / _maxSegundosDia : 0.0;
    final base = Colors.green;
    if (ratio >= 0.9) return base.shade700;
    if (ratio >= 0.72) return base.shade600;
    if (ratio >= 0.5) return base.shade500;
    if (ratio >= 0.28) return base.shade300;
    return base.shade100;
  }

  void _abrirDetalheDia(DateTime dia) {
    final key = _key(dia);
    final sessoesDoDia = _sessoes
        .where((s) => (s['data'] ?? '').toString().startsWith(key))
        .toList();
    final questoesDoDia = _questoes
        .where((q) => (q['data'] ?? '').toString().startsWith(key))
        .toList();
    final segundosTotal = _segundosPorDia[key] ?? 0;

    int resolvidas = 0;
    int acertos = 0;
    for (final q in questoesDoDia) {
      resolvidas += int.tryParse(q['resolvidas']?.toString() ?? '0') ?? 0;
      acertos += int.tryParse(q['acertos']?.toString() ?? '0') ?? 0;
    }

    // Agrupa tempo por matéria nesse dia
    final Map<String, int> segundosPorMateria = {};
    for (final s in sessoesDoDia) {
      final materiaId = (s['materiaId'] ?? '').toString();
      final nome =
          _materias.firstWhere(
            (m) => m['id'].toString() == materiaId,
            orElse: () => {},
          )['nome'] ??
          'Geral';
      final seg = int.tryParse(s['duracaoSegundos']?.toString() ?? '0') ?? 0;
      segundosPorMateria[nome] = (segundosPorMateria[nome] ?? 0) + seg;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.5,
        maxChildSize: 0.85,
        expand: false,
        builder: (context, scrollController) => Padding(
          padding: const EdgeInsets.all(20),
          child: ListView(
            controller: scrollController,
            children: [
              Text(
                '${dia.day}/${dia.month}/${dia.year}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _chipResumoDia(
                    'Tempo',
                    _formatarTempo(segundosTotal),
                    Icons.timer_outlined,
                  ),
                  const SizedBox(width: 8),
                  _chipResumoDia(
                    'Questões',
                    resolvidas.toString(),
                    Icons.checklist,
                  ),
                  const SizedBox(width: 8),
                  _chipResumoDia(
                    'Acertos',
                    resolvidas > 0
                        ? '${((acertos / resolvidas) * 100).round()}%'
                        : '—',
                    Icons.track_changes,
                  ),
                ],
              ),
              const SizedBox(height: 20),
              if (segundosPorMateria.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'Nenhum estudo registrado neste dia.',
                    style: TextStyle(color: Colors.grey),
                  ),
                )
              else ...[
                const Text(
                  'POR MATÉRIA',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 8),
                ...segundosPorMateria.entries.map(
                  (e) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(e.key, overflow: TextOverflow.ellipsis),
                        ),
                        Text(
                          _formatarTempo(e.value),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _chipResumoDia(String rotulo, String valor, IconData icone) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Theme.of(context).dividerColor),
        ),
        child: Column(
          children: [
            Icon(icone, size: 16, color: Colors.blueAccent),
            const SizedBox(height: 4),
            Text(
              valor,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            Text(
              rotulo,
              style: const TextStyle(fontSize: 9, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _construirHeatmap() {
    final scheme = Theme.of(context).colorScheme;
    final hoje = DateTime.now();
    // Alinha o fim ao domingo da semana atual, início N semanas atrás numa segunda-feira.
    final fimSemana = hoje.add(Duration(days: 7 - hoje.weekday));
    final inicio = fimSemana.subtract(Duration(days: _semanasExibidas * 7 - 1));
    final inicioSegunda = inicio.subtract(Duration(days: inicio.weekday - 1));

    final semanas = <List<DateTime>>[];
    for (int w = 0; w < _semanasExibidas; w++) {
      semanas.add(
        List.generate(7, (d) => inicioSegunda.add(Duration(days: w * 7 + d))),
      );
    }

    const rotulosDias = ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      reverse: true, // já abre mostrando os dias mais recentes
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
                    style: const TextStyle(fontSize: 8, color: Colors.grey),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          ...semanas.map((semana) {
            return Padding(
              padding: const EdgeInsets.only(right: 3),
              child: Column(
                children: semana.map((dia) {
                  final dentroDoIntervalo = !dia.isAfter(hoje);
                  final key = _key(dia);
                  final segundos = _segundosPorDia[key] ?? 0;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: GestureDetector(
                      onTap: dentroDoIntervalo
                          ? () => _abrirDetalheDia(dia)
                          : null,
                      child: Tooltip(
                        message: dentroDoIntervalo
                            ? '${dia.day}/${dia.month}: ${_formatarTempo(segundos)}'
                            : '',
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: _corIntensidade(
                              segundos,
                              dentroDoIntervalo,
                              scheme,
                            ),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            );
          }),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Histórico')),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _carregar,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Row(
                    children: [
                      _cartaoResumo(
                        'Esta semana',
                        _formatarTempo(_horasSemana),
                        Colors.blue,
                        Icons.calendar_view_week,
                      ),
                      const SizedBox(width: 10),
                      _cartaoResumo(
                        'Este mês',
                        _formatarTempo(_horasMes),
                        Colors.purple,
                        Icons.calendar_month,
                      ),
                      const SizedBox(width: 10),
                      _cartaoResumo(
                        'Sequência',
                        '$_streakAtual dia(s)',
                        Colors.orange,
                        Icons.local_fire_department_outlined,
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'DIAS ESTUDADOS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Arraste pra ver mais semanas • toque num dia pra ver detalhes',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                  const SizedBox(height: 12),
                  _construirHeatmap(),
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }

  Widget _cartaoResumo(String titulo, String valor, Color cor, IconData icone) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: cor.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cor.withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icone, size: 16, color: cor),
            const SizedBox(height: 6),
            Text(
              valor,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: cor,
              ),
            ),
            Text(
              titulo,
              style: TextStyle(
                fontSize: 9,
                color: cor.withValues(alpha: 0.85),
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:convert';
import 'package:flutter/material.dart';
import '../db/app_storage.dart';
import '../cronometro_screen.dart';
import '../log_utils.dart';
import '../desktop/layout_desktop.dart';

part 'tela_cronograma_desktop.dart';

class TelaCronograma extends StatefulWidget {
  final Map<String, dynamic> concurso;
  const TelaCronograma({super.key, required this.concurso});

  @override
  State<TelaCronograma> createState() => _TelaCronogramaState();
}

class _DiaSemana {
  final String chave; // seg, ter, qua, qui, sex, sab, dom
  final String rotulo;
  double horas;
  _DiaSemana(this.chave, this.rotulo, this.horas);
}

class _AlocacaoDia {
  final String materiaId;
  final String materiaNome;
  final double horas;
  _AlocacaoDia(this.materiaId, this.materiaNome, this.horas);
}

class _TelaCronogramaState extends State<TelaCronograma> {
  bool _carregando = true;
  List<Map<String, dynamic>> _materias = [];
  List<Map<String, dynamic>> _topicos = [];
  List<Map<String, dynamic>> _questoes = [];

  final List<_DiaSemana> _dias = [
    _DiaSemana('seg', 'Segunda', 2),
    _DiaSemana('ter', 'Terça', 2),
    _DiaSemana('qua', 'Quarta', 2),
    _DiaSemana('qui', 'Quinta', 2),
    _DiaSemana('sex', 'Sexta', 2),
    _DiaSemana('sab', 'Sábado', 3),
    _DiaSemana('dom', 'Domingo', 1),
  ];

  // materiaId -> peso calculado (0 a 1, já normalizado)
  final Map<String, double> _pesos = {};
  // chave do dia -> lista de alocações
  final Map<String, List<_AlocacaoDia>> _grade = {};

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
      // cronograma sugerido simplesmente fica sem essa fonte de dados.
      logErroTratado('TelaCronograma._lerLista', e);
    }
    return [];
  }

  Future<void> _carregar() async {
    setState(() => _carregando = true);
    final prefs = await AppStorage.getInstance();
    final idConcurso = widget.concurso['id'].toString();

    final todasMaterias = await _lerLista(prefs, 'ct_materias');
    final todosTopicos = await _lerLista(prefs, 'ct_topicos');
    final todasQuestoes = await _lerLista(prefs, 'ct_questoes');

    final materias = todasMaterias.where((m) {
      final cid =
          (m['concursoId'] ?? m['concurso_id'] ?? m['id_concurso'] ?? '')
              .toString();
      return cid == idConcurso;
    }).toList();
    final idsMaterias = materias.map((m) => m['id'].toString()).toSet();
    final topicos = todosTopicos
        .where((t) => idsMaterias.contains((t['materiaId'] ?? '').toString()))
        .toList();
    final questoes = todasQuestoes
        .where((q) => (q['concursoId'] ?? '').toString() == idConcurso)
        .toList();

    // Carrega configuração de horas por dia salva anteriormente, se houver.
    final configJson = prefs.getString('ct_cronograma_config_$idConcurso');
    if (configJson != null && configJson.isNotEmpty) {
      try {
        final cfg = jsonDecode(configJson) as Map;
        for (final dia in _dias) {
          if (cfg[dia.chave] != null) {
            dia.horas = (num.tryParse(cfg[dia.chave].toString()) ?? dia.horas)
                .toDouble();
          }
        }
      } catch (e) {
        // Configuração de horas salva em formato antigo/corrompido: segue
        // com os valores padrão de `_dias` já definidos acima.
        logErroTratado('TelaCronograma._carregar[config]', e);
      }
    }

    setState(() {
      _materias = materias;
      _topicos = topicos;
      _questoes = questoes;
      _carregando = false;
    });
    _calcular();
  }

  Future<void> _salvarConfig() async {
    final prefs = await AppStorage.getInstance();
    final idConcurso = widget.concurso['id'].toString();
    final cfg = {for (final d in _dias) d.chave: d.horas};
    await prefs.setString('ct_cronograma_config_$idConcurso', jsonEncode(cfg));
  }

  // ── Peso por matéria: 60% "quanto falta estudar" + 40% "quão fraco está" ──
  void _calcular() {
    _pesos.clear();
    for (final m in _materias) {
      final materiaId = m['id'].toString();
      final topicosDaMateria = _topicos
          .where((t) => (t['materiaId'] ?? '').toString() == materiaId)
          .toList();
      final totalTopicos = topicosDaMateria.length;
      final estudados = topicosDaMateria
          .where((t) => t['estudado'] == true)
          .length;
      final percFaltaEstudar = totalTopicos > 0
          ? 1 - (estudados / totalTopicos)
          : 0.7; // sem tópicos cadastrados: peso neutro-alto

      final questoesDaMateria = _questoes.where(
        (q) => (q['materiaId'] ?? '').toString() == materiaId,
      );
      int resolvidas = 0;
      int acertos = 0;
      for (final q in questoesDaMateria) {
        resolvidas += int.tryParse(q['resolvidas']?.toString() ?? '0') ?? 0;
        acertos += int.tryParse(q['acertos']?.toString() ?? '0') ?? 0;
      }
      final percErro = resolvidas > 0
          ? 1 - (acertos / resolvidas)
          : 0.5; // sem histórico: peso neutro

      final peso = (percFaltaEstudar * 0.6) + (percErro * 0.4);
      _pesos[materiaId] = peso <= 0
          ? 0.05
          : peso; // nunca zera de vez — toda matéria continua aparecendo, só com menos peso
    }

    final somaPesos = _pesos.values.fold<double>(0, (a, b) => a + b);
    if (somaPesos > 0) {
      _pesos.updateAll((k, v) => v / somaPesos);
    }

    _distribuirNaGrade();
  }

  void _distribuirNaGrade() {
    _grade.clear();
    for (final d in _dias) {
      _grade[d.chave] = [];
    }
    if (_materias.isEmpty) return;

    final totalHorasSemana = _dias.fold<double>(0, (a, d) => a + d.horas);
    if (totalHorasSemana <= 0) return;

    // Horas-alvo por matéria na semana, proporcional ao peso.
    final Map<String, double> horasRestantes = {
      for (final m in _materias)
        m['id'].toString():
            (_pesos[m['id'].toString()] ?? 0) * totalHorasSemana,
    };

    for (final dia in _dias) {
      double disponivelNoDia = dia.horas;
      if (disponivelNoDia <= 0) continue;

      // Preenche o dia priorizando quem tem mais horas restantes, em
      // blocos de até 1h30 por vez — evita o dia inteiro numa matéria só.
      while (disponivelNoDia > 0.01) {
        final candidatos = _materias
            .where((m) => (horasRestantes[m['id'].toString()] ?? 0) > 0.01)
            .toList();
        if (candidatos.isEmpty) break;
        candidatos.sort(
          (a, b) => (horasRestantes[b['id'].toString()] ?? 0).compareTo(
            horasRestantes[a['id'].toString()] ?? 0,
          ),
        );
        final escolhida = candidatos.first;
        final materiaId = escolhida['id'].toString();

        final bloco = [
          horasRestantes[materiaId]!,
          disponivelNoDia,
          1.5,
        ].reduce((a, b) => a < b ? a : b);
        final blocoArredondado =
            (bloco * 2).round() / 2.0; // arredonda pra 0.5h
        final blocoFinal = blocoArredondado <= 0
            ? 0.5.clamp(0, disponivelNoDia)
            : blocoArredondado.clamp(0.5, disponivelNoDia);

        _grade[dia.chave]!.add(
          _AlocacaoDia(
            materiaId,
            escolhida['nome'] ?? 'Matéria',
            blocoFinal.toDouble(),
          ),
        );
        horasRestantes[materiaId] = (horasRestantes[materiaId]! - blocoFinal)
            .clamp(0, double.infinity);
        disponivelNoDia -= blocoFinal;
      }
    }
    setState(() {});
  }

  Future<void> _abrirConfiguracao() async {
    Widget folha(BuildContext context) => StatefulBuilder(
      builder: (context, setStateDialog) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Horas disponíveis por dia',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            ..._dias.map(
              (dia) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    SizedBox(width: 80, child: Text(dia.rotulo)),
                    Expanded(
                      child: Slider(
                        value: dia.horas.clamp(0, 8),
                        min: 0,
                        max: 8,
                        divisions: 16,
                        label: '${dia.horas}h',
                        onChanged: (v) => setStateDialog(() => dia.horas = v),
                      ),
                    ),
                    SizedBox(
                      width: 36,
                      child: Text('${dia.horas}h', textAlign: TextAlign.end),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  await _salvarConfig();
                  _calcular();
                  if (!context.mounted) return;
                  Navigator.pop(context);
                },
                child: const Text('Salvar e recalcular'),
              ),
            ),
          ],
        ),
      ),
    );
    if (usarLayoutDesktop()) {
      await showDialog<void>(
        context: context,
        builder: (context) =>
            Dialog(child: SizedBox(width: 520, child: folha(context))),
      );
      _atualizar(() {});
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: folha,
    );
  }

  void _abrirCronometroPara(String materiaId) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CronometroScreen(
          concursoIdInicial: widget.concurso['id'].toString(),
          materiaIdInicial: materiaId,
        ),
      ),
    );
  }

  void _atualizar(VoidCallback mudanca) => setState(mudanca);

  @override
  Widget build(BuildContext context) {
    if (usarLayoutDesktop()) return _construirDesktop(context);

    final totalHorasSemana = _dias.fold<double>(0, (a, d) => a + d.horas);
    return DefaultTabController(
      length: _dias.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Cronograma Inteligente'),
          actions: [
            IconButton(
              icon: const Icon(Icons.tune),
              tooltip: 'Configurar horas',
              onPressed: _abrirConfiguracao,
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabs: _dias
                .map((d) => Tab(text: d.rotulo.substring(0, 3)))
                .toList(),
          ),
        ),
        body: _carregando
            ? const Center(child: CircularProgressIndicator())
            : _materias.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Cadastre matérias neste concurso para gerar o cronograma.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              )
            : Column(
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    color: Colors.blueAccent.withValues(alpha: 0.06),
                    child: Text(
                      'Distribuição baseada em progresso e desempenho em questões — total de ${totalHorasSemana.toStringAsFixed(1)}h/semana. Toque em ⚙️ pra ajustar as horas por dia.',
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      children: _dias.map((dia) => _construirDia(dia)).toList(),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _construirDia(_DiaSemana dia) {
    final alocacoes = _grade[dia.chave] ?? [];
    if (dia.horas <= 0) {
      return Center(
        child: Text(
          'Nenhuma hora disponível configurada para ${dia.rotulo}.',
          style: const TextStyle(color: Colors.grey),
        ),
      );
    }
    if (alocacoes.isEmpty) {
      return const Center(
        child: Text(
          'Nada a estudar aqui — todas as matérias já estão com boa cobertura!',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: alocacoes.length,
      itemBuilder: (context, index) {
        final a = alocacoes[index];
        final pesoPercentual = ((_pesos[a.materiaId] ?? 0) * 100).round();
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.blueAccent.withValues(alpha: 0.12),
              child: Text(
                '${a.horas.toStringAsFixed(a.horas.truncateToDouble() == a.horas ? 0 : 1)}h',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Colors.blueAccent,
                ),
              ),
            ),
            title: Text(
              a.materiaNome,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            subtitle: Text(
              'Prioridade: $pesoPercentual% do foco da semana',
              style: const TextStyle(fontSize: 11),
            ),
            trailing: IconButton(
              icon: const Icon(
                Icons.play_circle_fill,
                color: Color(0xFF27ae60),
              ),
              tooltip: 'Iniciar estudo',
              onPressed: () => _abrirCronometroPara(a.materiaId),
            ),
          ),
        );
      },
    );
  }
}

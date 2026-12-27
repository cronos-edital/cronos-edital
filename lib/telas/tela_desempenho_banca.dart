import '../app_theme.dart';
import 'package:flutter/material.dart';
import '../desktop/layout_desktop.dart';

import '../cronometro_screen.dart';
import '../db/app_storage.dart';
import '../log_utils.dart';
import '../servicos/desempenho_banca_service.dart';

/// Desempenho por banca e por assunto (issue #77).
class TelaDesempenhoBanca extends StatefulWidget {
  const TelaDesempenhoBanca({super.key, this.concursoId, this.nomeConcurso});

  /// `null` = todos os concursos.
  final String? concursoId;
  final String? nomeConcurso;

  @override
  State<TelaDesempenhoBanca> createState() => _TelaDesempenhoBancaState();
}

class _TelaDesempenhoBancaState extends State<TelaDesempenhoBanca> {
  int? _dias = 90;
  bool _carregando = true;
  Map<String, List<Map<String, dynamic>>> _dados = {};

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final s = await AppStorage.getInstance();
    final dados = <String, List<Map<String, dynamic>>>{};
    for (final k in const [
      'ct_concursos',
      'ct_materias',
      'ct_topicos',
      'ct_questoes',
      'ct_simulados',
      'ct_caderno_erros',
    ]) {
      try {
        dados[k] = (await s.lerListaJsonProtegida(
          k,
          origem: 'desempenho',
        )).whereType<Map>().map(Map<String, dynamic>.from).toList();
      } catch (e) {
        logErroTratado('TelaDesempenhoBanca[$k]', e);
        dados[k] = [];
      }
    }
    if (!mounted) return;
    setState(() {
      _dados = dados;
      _carregando = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final desde = _dias == null
        ? null
        : DateTime.now().subtract(Duration(days: _dias!));
    final d = _carregando
        ? null
        : calcularDesempenhoBanca(
            concursos: _dados['ct_concursos']!,
            materias: _dados['ct_materias']!,
            topicos: _dados['ct_topicos']!,
            questoes: _dados['ct_questoes']!,
            simulados: _dados['ct_simulados']!,
            cadernoErros: _dados['ct_caderno_erros']!,
            desde: desde,
            concursoId: widget.concursoId,
          );
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.nomeConcurso == null
              ? 'Desempenho por banca'
              : 'Desempenho — ${widget.nomeConcurso}',
          style: const TextStyle(fontSize: 16),
        ),
      ),
      body: d == null
          ? const Center(child: CircularProgressIndicator())
          : usarLayoutDesktop()
          ? _corpoDesktop(d)
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                ..._periodo(),
                ..._fracos(d),
                const SizedBox(height: 24),
                ..._porBancaEAssunto(d),
              ],
            ),
    );
  }

  Widget _corpoDesktop(DesempenhoBanca d) {
    Widget coluna(List<Widget> filhos) => Expanded(
      child: ListView(padding: const EdgeInsets.all(16), children: filhos),
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Column(children: _periodo()),
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [coluna(_fracos(d)), coluna(_porBancaEAssunto(d))],
          ),
        ),
      ],
    );
  }

  List<Widget> _periodo() => [
    SegmentedButton<int?>(
      segments: const [
        ButtonSegment(value: 30, label: Text('30 d')),
        ButtonSegment(value: 90, label: Text('90 d')),
        ButtonSegment(value: 365, label: Text('1 ano')),
        ButtonSegment(value: null, label: Text('Tudo')),
      ],
      selected: {_dias},
      onSelectionChanged: (s) => setState(() => _dias = s.first),
    ),
    const SizedBox(height: 16),
  ];

  List<Widget> _fracos(DesempenhoBanca d) => [
    _titulo('Pontos fracos'),
    if (d.pontosFracos.isEmpty)
      const Text(
        'Ainda não há dados suficientes (mínimo de 5 questões por '
        'assunto ou erros repetidos no caderno).',
      )
    else
      for (final p in d.pontosFracos) _pontoFraco(p),
  ];

  List<Widget> _porBancaEAssunto(DesempenhoBanca d) => [
    _titulo('Por banca'),
    if (d.porBanca.isEmpty)
      const Text('Nenhuma questão registrada no período.'),
    for (final e in _ordenar(d.porBanca))
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: _barra(e.key, e.value),
        children: [
          for (final m in _ordenar(d.porBancaMateria[e.key] ?? {}))
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: _barra(m.key, m.value),
            ),
          if ((d.tendenciaMensal[e.key] ?? {}).length > 1)
            _tendencia(d.tendenciaMensal[e.key]!),
        ],
      ),
    const SizedBox(height: 24),
    _titulo('Por assunto'),
    if (d.porAssunto.isEmpty)
      const Text('Registre questões por tópico para ver os assuntos.'),
    for (final e in _ordenar(d.porAssunto, crescente: true).take(30))
      _barra(e.key, e.value),
  ];

  List<MapEntry<String, Placar>> _ordenar(
    Map<String, Placar> m, {
    bool crescente = false,
  }) {
    final l = m.entries.where((e) => e.value.resolvidas > 0).toList();
    l.sort(
      (a, b) => crescente
          ? a.value.taxaSuavizada.compareTo(b.value.taxaSuavizada)
          : b.value.resolvidas.compareTo(a.value.resolvidas),
    );
    return l;
  }

  Widget _titulo(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      t,
      style: Theme.of(
        context,
      ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
    ),
  );

  Color _cor(double taxa) => taxa >= 0.8
      ? context.cores.sucesso
      : (taxa >= 0.6 ? context.cores.alerta : context.cores.erro);

  Widget _barra(String rotulo, Placar p) {
    final taxa = p.taxa ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(rotulo, overflow: TextOverflow.ellipsis)),
              Text(
                '${(taxa * 100).toStringAsFixed(0)}% · ${p.acertos}/${p.resolvidas}',
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 2),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: taxa,
              minHeight: 6,
              color: _cor(taxa),
              backgroundColor: _cor(taxa).withValues(alpha: 0.15),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tendencia(Map<String, Placar> meses) {
    final chaves = meses.keys.toList()..sort();
    final ultimos = chaves.length > 6
        ? chaves.sublist(chaves.length - 6)
        : chaves;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 0, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final k in ultimos)
            Expanded(
              child: Column(
                children: [
                  Text(
                    '${((meses[k]!.taxa ?? 0) * 100).round()}%',
                    style: const TextStyle(fontSize: 10),
                  ),
                  Container(
                    height: 40 * (meses[k]!.taxa ?? 0) + 2,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    color: _cor(meses[k]!.taxa ?? 0),
                  ),
                  Text(k.substring(5), style: const TextStyle(fontSize: 10)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _pontoFraco(PontoFraco p) {
    final taxa = p.placar.taxa;
    return Card(
      child: ListTile(
        leading: Icon(Icons.trending_down, color: context.cores.erro),
        title: Text('${p.materia} › ${p.topico}'),
        subtitle: Text(
          [
            if (taxa != null)
              '${(taxa * 100).round()}% de acerto em ${p.placar.resolvidas}',
            if (p.errosNoCaderno > 0) '${p.errosNoCaderno} erro(s) no caderno',
          ].join(' · '),
        ),
        trailing: p.materiaId == null
            ? null
            : TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        CronometroScreen(materiaIdInicial: p.materiaId),
                  ),
                ),
                child: const Text('Estudar'),
              ),
      ),
    );
  }
}

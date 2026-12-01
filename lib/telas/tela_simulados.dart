import 'package:flutter/material.dart';
import '../domain/models/concurso.dart';
import '../domain/models/materia.dart';
import '../domain/models/simulado.dart';
import '../domain/repositories/domain_repository.dart';
import '../servicos/premium_servidor.dart';
import 'tela_ranking.dart';
import 'tela_simulado_cronometrado.dart';

class TelaSimulados extends StatefulWidget {
  final Concurso concurso;
  final PremiumServidor? servidor;
  const TelaSimulados({super.key, required this.concurso, this.servidor});

  @override
  State<TelaSimulados> createState() => _TelaSimuladosState();
}

class _TelaSimuladosState extends State<TelaSimulados> {
  bool _carregando = true;
  List<Simulado> _simulados = [];
  List<Materia> _materias = [];
  bool _rankingDisponivel = false;

  @override
  void initState() {
    super.initState();
    _carregar();
    _consultarRanking();
  }

  Future<void> _consultarRanking() async {
    final disponivel = await (widget.servidor ?? PremiumServidor()).disponivel(
      '/api/premium/ranking',
      'habilitado',
    );
    if (mounted) setState(() => _rankingDisponivel = disponivel);
  }

  Future<void> _carregar() async {
    setState(() => _carregando = true);
    final repository = await DomainRepository.create();
    final todos = await repository.listarSimulados();
    final todasMaterias = await repository.listarMaterias();

    final simulados =
        todos
            .where((simulado) => simulado.concursoId == widget.concurso.id)
            .toList()
          ..sort((a, b) => b.criadoEm.compareTo(a.criadoEm));
    final materias = todasMaterias
        .where((materia) => materia.concursoId == widget.concurso.id)
        .toList();

    if (!mounted) return;
    setState(() {
      _simulados = simulados;
      _materias = materias;
      _carregando = false;
    });
  }

  Future<void> _salvarTodos() async {
    final repository = await DomainRepository.create();
    final todos = await repository.listarSimulados();
    final outrosConcursos = todos
        .where((simulado) => simulado.concursoId != widget.concurso.id)
        .toList();
    await repository.salvarSimulados([...outrosConcursos, ..._simulados]);
  }

  Color _corNota(num pct) {
    if (pct >= 70) return Colors.green;
    if (pct >= 50) return Colors.orange;
    return Colors.red;
  }

  String _fmtData(DateTime data) =>
      '${data.day.toString().padLeft(2, '0')}/${data.month.toString().padLeft(2, '0')}/${data.year}';

  double? get _mediaGeral {
    if (_simulados.isEmpty) return null;
    final soma = _simulados.fold<double>(
      0,
      (acc, simulado) => acc + simulado.notaGeral,
    );
    return soma / _simulados.length;
  }

  Future<void> _excluir(Simulado simulado) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir simulado?'),
        content: Text(
          '"${simulado.nome}" será removido. Essa ação não pode ser desfeita.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    setState(() => _simulados.removeWhere((item) => item.id == simulado.id));
    await _salvarTodos();
  }

  Future<void> _abrirFormulario({Simulado? existente}) async {
    final nomeController = TextEditingController(text: existente?.nome ?? '');
    final notaController = TextEditingController(
      text: existente == null ? '' : _fmtNota(existente.notaGeral),
    );
    final obsController = TextEditingController(
      text: existente?.observacoes ?? '',
    );
    var data = existente?.criadoEm ?? DateTime.now();
    final controllersPorMateria = {
      for (final materia in _materias)
        materia.id: TextEditingController(
          text: existente?.notasPorMateria[materia.id]?.toString() ?? '',
        ),
    };

    final salvou = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          title: Text(existente == null ? 'Novo simulado' : 'Editar simulado'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nomeController,
                  decoration: const InputDecoration(
                    labelText: 'Nome do simulado',
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_month, size: 16),
                  label: Text('${data.day}/${data.month}/${data.year}'),
                  onPressed: () async {
                    final escolhida = await showDatePicker(
                      context: context,
                      initialDate: data,
                      firstDate: DateTime(2015),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (escolhida != null) {
                      setStateDialog(() => data = escolhida);
                    }
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notaController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Nota geral (0 a 100) *',
                    suffixText: '%',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: obsController,
                  decoration: const InputDecoration(
                    labelText: 'Observações (opcional)',
                  ),
                  maxLines: 2,
                ),
                if (_materias.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'NOTAS POR MATÉRIA (opcional)',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ..._materias.map(
                    (materia) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TextField(
                        controller: controllersPorMateria[materia.id],
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: materia.nome,
                          suffixText: '%',
                          isDense: true,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () {
                final pct = double.tryParse(
                  notaController.text.replaceAll(',', '.'),
                );
                if (nomeController.text.trim().isEmpty ||
                    pct == null ||
                    pct < 0 ||
                    pct > 100) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Preencha o nome e uma nota geral válida (0 a 100).',
                      ),
                    ),
                  );
                  return;
                }
                Navigator.pop(context, true);
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );

    String? nomeSalvo;
    String? obsSalva;
    double? notaSalva;
    Map<String, double>? notasMateriasSalvas;
    if (salvou == true) {
      nomeSalvo = nomeController.text.trim();
      obsSalva = obsController.text.trim();
      notaSalva = double.parse(notaController.text.replaceAll(',', '.'));
      final notasMaterias = <String, double>{};
      for (final entry in controllersPorMateria.entries) {
        final valor = double.tryParse(entry.value.text.replaceAll(',', '.'));
        if (valor != null && valor >= 0 && valor <= 100) {
          notasMaterias[entry.key] = valor;
        }
      }
      notasMateriasSalvas = notasMaterias;
    }

    nomeController.dispose();
    notaController.dispose();
    obsController.dispose();
    for (final controller in controllersPorMateria.values) {
      controller.dispose();
    }

    if (salvou != true || nomeSalvo == null || notaSalva == null) return;

    final novoSimulado = Simulado(
      id: existente?.id ?? 'sim_${DateTime.now().microsecondsSinceEpoch}',
      concursoId: widget.concurso.id,
      nome: nomeSalvo,
      criadoEm: data,
      notaGeral: notaSalva,
      observacoes: obsSalva == null || obsSalva.isEmpty ? null : obsSalva,
      notasPorMateria: notasMateriasSalvas ?? const {},
      extras: existente?.extras ?? const {},
    );

    setState(() {
      if (existente != null) {
        final index = _simulados.indexWhere((item) => item.id == existente.id);
        if (index >= 0) _simulados[index] = novoSimulado;
      } else {
        _simulados.insert(0, novoSimulado);
      }
      _simulados.sort((a, b) => b.criadoEm.compareTo(a.criadoEm));
    });
    await _salvarTodos();
  }

  void _verDetalhes(Simulado simulado) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    simulado.nome,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  '${_fmtNota(simulado.notaGeral)}%',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: _corNota(simulado.notaGeral),
                  ),
                ),
              ],
            ),
            Text(
              _fmtData(simulado.criadoEm),
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
            if ((simulado.observacoes ?? '').isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(simulado.observacoes!, style: const TextStyle(fontSize: 13)),
            ],
            if (simulado.notasPorMateria.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text(
                'POR MATÉRIA',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey,
                ),
              ),
              const SizedBox(height: 8),
              ...simulado.notasPorMateria.entries.map((entry) {
                final materia = _materias
                    .where((item) => item.id == entry.key)
                    .firstOrNull;
                final nomeMateria = materia?.nome ?? 'Matéria';
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          nomeMateria,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '${_fmtNota(entry.value)}%',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: _corNota(entry.value),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      _abrirFormulario(existente: simulado);
                    },
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Editar'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      _excluir(simulado);
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      side: const BorderSide(color: Colors.red),
                    ),
                    icon: const Icon(Icons.delete_outline, size: 16),
                    label: const Text('Excluir'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  String _fmtNota(num? valor) {
    final nota = valor ?? 0;
    return nota == nota.roundToDouble()
        ? nota.toStringAsFixed(0)
        : nota.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Simulados'),
        actions: [
          if (_rankingDisponivel)
            IconButton(
              icon: const Icon(Icons.leaderboard_outlined),
              tooltip: 'Ranking da semana',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => TelaRanking(concursoId: widget.concurso.id),
                ),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.timer_outlined),
            tooltip: 'Fazer simulado cronometrado',
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => TelaSimuladoCronometrado(
                    concurso: widget.concurso,
                    materias: _materias,
                  ),
                ),
              );
              if (mounted) await _carregar();
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: null,
        onPressed: () => _abrirFormulario(),
        child: const Icon(Icons.add),
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _carregar,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_simulados.isNotEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: Colors.blueAccent.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.blueAccent.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'MÉDIA GERAL',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.grey,
                                ),
                              ),
                              Text(
                                '${_fmtNota(_mediaGeral)}%',
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                  color: _corNota(_mediaGeral ?? 0),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            '${_simulados.length} simulado(s)',
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (_simulados.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(
                        child: Text(
                          'Nenhum simulado registrado ainda.\nToque em + para adicionar.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey),
                        ),
                      ),
                    )
                  else
                    ..._simulados.map((simulado) {
                      final pct = simulado.notaGeral;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          onTap: () => _verDetalhes(simulado),
                          leading: CircleAvatar(
                            backgroundColor: _corNota(
                              pct,
                            ).withValues(alpha: 0.15),
                            child: Text(
                              _fmtNota(pct),
                              style: TextStyle(
                                color: _corNota(pct),
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                              ),
                            ),
                          ),
                          title: Text(
                            simulado.nome,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          subtitle: Text(
                            _fmtData(simulado.criadoEm),
                            style: const TextStyle(fontSize: 11),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                        ),
                      );
                    }),
                ],
              ),
            ),
    );
  }
}

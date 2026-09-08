import 'dart:convert';
import 'package:flutter/material.dart';
import '../db/app_storage.dart';
import '../log_utils.dart';

class TelaSimulados extends StatefulWidget {
  final Map<String, dynamic> concurso;
  const TelaSimulados({super.key, required this.concurso});

  @override
  State<TelaSimulados> createState() => _TelaSimuladosState();
}

class _TelaSimuladosState extends State<TelaSimulados> {
  bool _carregando = true;
  List<Map<String, dynamic>> _simulados = [];
  List<Map<String, dynamic>> _materias = [];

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
      // Coleção salva em formato antigo/corrompido: trata como vazia — a
      // tela de simulados simplesmente fica sem essa fonte de dados.
      logErroTratado('TelaSimulados._lerLista', e);
    }
    return [];
  }

  Future<void> _carregar() async {
    setState(() => _carregando = true);
    final prefs = await AppStorage.getInstance();
    final idConcurso = widget.concurso['id'].toString();

    final todos = await _lerLista(prefs, 'ct_simulados');
    final todasMaterias = await _lerLista(prefs, 'ct_materias');

    final simulados =
        todos
            .where((s) => (s['concursoId'] ?? '').toString() == idConcurso)
            .toList()
          ..sort(
            (a, b) => (b['criadoEm'] ?? '').toString().compareTo(
              (a['criadoEm'] ?? '').toString(),
            ),
          );
    final materias = todasMaterias.where((m) {
      final cid =
          (m['concursoId'] ?? m['concurso_id'] ?? m['id_concurso'] ?? '')
              .toString();
      return cid == idConcurso;
    }).toList();

    setState(() {
      _simulados = simulados;
      _materias = materias;
      _carregando = false;
    });
  }

  Future<void> _salvarTodos() async {
    final prefs = await AppStorage.getInstance();
    final todos = await _lerLista(prefs, 'ct_simulados');
    final idConcurso = widget.concurso['id'].toString();
    final outrosConcursos = todos
        .where((s) => (s['concursoId'] ?? '').toString() != idConcurso)
        .toList();
    await prefs.setString(
      'ct_simulados',
      jsonEncode([...outrosConcursos, ..._simulados]),
    );
  }

  Color _corNota(num pct) {
    if (pct >= 70) return Colors.green;
    if (pct >= 50) return Colors.orange;
    return Colors.red;
  }

  String _fmtData(String iso) {
    if (iso.length < 10) return iso;
    final p = iso.substring(0, 10).split('-');
    return '${p[2]}/${p[1]}/${p[0]}';
  }

  double? get _mediaGeral {
    if (_simulados.isEmpty) return null;
    final soma = _simulados.fold<double>(
      0,
      (acc, s) => acc + (num.tryParse(s['pct']?.toString() ?? '0') ?? 0),
    );
    return soma / _simulados.length;
  }

  Future<void> _excluir(Map<String, dynamic> sim) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir simulado?'),
        content: Text(
          '"${sim['nome']}" será removido. Essa ação não pode ser desfeita.',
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
    setState(() => _simulados.removeWhere((s) => s['id'] == sim['id']));
    await _salvarTodos();
  }

  Future<void> _abrirFormulario({Map<String, dynamic>? existente}) async {
    final nomeController = TextEditingController(
      text: existente?['nome'] ?? '',
    );
    final notaController = TextEditingController(
      text: existente?['pct']?.toString() ?? '',
    );
    final obsController = TextEditingController(text: existente?['obs'] ?? '');
    DateTime data =
        existente != null &&
            (existente['criadoEm']?.toString().length ?? 0) >= 10
        ? DateTime.tryParse(existente['criadoEm'].toString()) ?? DateTime.now()
        : DateTime.now();

    final notasMateriasExistentes = (existente?['notasMaterias'] is Map)
        ? Map<String, dynamic>.from(existente!['notasMaterias'])
        : <String, dynamic>{};
    final controllersPorMateria = {
      for (final m in _materias)
        m['id'].toString(): TextEditingController(
          text: notasMateriasExistentes[m['id'].toString()]?.toString() ?? '',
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
                    (m) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TextField(
                        controller: controllersPorMateria[m['id'].toString()],
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: m['nome'] ?? 'Matéria',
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

    // [CORREÇÃO] Dispose aplicado em todos os controllers para evitar vazamento de memória
    nomeController.dispose();
    notaController.dispose();
    obsController.dispose();
    for (final controller in controllersPorMateria.values) {
      controller.dispose();
    }

    if (salvou != true) return;

    final notasMaterias = <String, double>{};
    controllersPorMateria.forEach((materiaId, controller) {
      final val = double.tryParse(controller.text.replaceAll(',', '.'));
      if (val != null) notasMaterias[materiaId] = val;
    });

    final dataKey =
        '${data.year.toString().padLeft(4, '0')}-${data.month.toString().padLeft(2, '0')}-${data.day.toString().padLeft(2, '0')}';
    final novoSim = {
      'id': existente?['id'] ?? 'sim_${DateTime.now().microsecondsSinceEpoch}',
      'concursoId': widget.concurso['id'].toString(),
      'nome': nomeController.text.trim(),
      'criadoEm': dataKey,
      'pct': double.parse(notaController.text.replaceAll(',', '.')),
      'obs': obsController.text.trim(),
      'notasMaterias': notasMaterias.isEmpty ? null : notasMaterias,
    };

    setState(() {
      if (existente != null) {
        final idx = _simulados.indexWhere((s) => s['id'] == existente['id']);
        if (idx >= 0) _simulados[idx] = novoSim;
      } else {
        _simulados.insert(0, novoSim);
      }
      _simulados.sort(
        (a, b) => (b['criadoEm'] ?? '').toString().compareTo(
          (a['criadoEm'] ?? '').toString(),
        ),
      );
    });
    await _salvarTodos();
  }

  void _verDetalhes(Map<String, dynamic> sim) {
    final notasMaterias = (sim['notasMaterias'] is Map)
        ? Map<String, dynamic>.from(sim['notasMaterias'])
        : <String, dynamic>{};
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
                    sim['nome'] ?? '',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  '${_fmtNota(sim['pct'])}%',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: _corNota(num.tryParse(sim['pct'].toString()) ?? 0),
                  ),
                ),
              ],
            ),
            Text(
              _fmtData(sim['criadoEm']?.toString() ?? ''),
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
            if ((sim['obs'] ?? '').toString().isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(sim['obs'], style: const TextStyle(fontSize: 13)),
            ],
            if (notasMaterias.isNotEmpty) ...[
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
              ...notasMaterias.entries.map((e) {
                final nomeMateria =
                    _materias.firstWhere(
                      (m) => m['id'].toString() == e.key,
                      orElse: () => {},
                    )['nome'] ??
                    'Matéria';
                final valor = num.tryParse(e.value.toString()) ?? 0;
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
                        '${_fmtNota(valor)}%',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: _corNota(valor),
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
                      _abrirFormulario(existente: sim);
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
                      _excluir(sim);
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

  String _fmtNota(dynamic valor) {
    final n = num.tryParse(valor?.toString() ?? '0') ?? 0;
    return n == n.roundToDouble() ? n.toStringAsFixed(0) : n.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Simulados')),
      floatingActionButton: FloatingActionButton(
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
                    ..._simulados.map((sim) {
                      final pct =
                          num.tryParse(sim['pct']?.toString() ?? '0') ?? 0;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          onTap: () => _verDetalhes(sim),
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
                            sim['nome'] ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          subtitle: Text(
                            _fmtData(sim['criadoEm']?.toString() ?? ''),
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

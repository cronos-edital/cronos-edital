import '../app_theme.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../db/app_storage.dart';
import '../log_utils.dart';
import '../desktop/layout_desktop.dart';

part 'tela_revisoes_desktop.dart';

class TelaRevisoes extends StatefulWidget {
  final Map<String, dynamic> concurso;
  const TelaRevisoes({super.key, required this.concurso});

  @override
  State<TelaRevisoes> createState() => _TelaRevisoesState();
}

class _TelaRevisoesState extends State<TelaRevisoes>
    with SingleTickerProviderStateMixin {
  bool _carregando = true;
  List<Map<String, dynamic>> _topicos = [];
  List<Map<String, dynamic>> _subtopicos = [];
  List<Map<String, dynamic>> _materias = [];
  List<Map<String, dynamic>> _revisoes = [];
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _carregar();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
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
      // tela de revisões simplesmente fica sem essa fonte de dados.
      logErroTratado('TelaRevisoes._lerLista', e);
    }
    return [];
  }

  Future<void> _carregar() async {
    setState(() => _carregando = true);
    final prefs = await AppStorage.getInstance();
    final idConcurso = widget.concurso['id'].toString();

    final todasMaterias = await _lerLista(prefs, 'ct_materias');
    final todosTopicos = await _lerLista(prefs, 'ct_topicos');
    final todosSubtopicos = await _lerLista(prefs, 'ct_subtopicos');
    final todasRevisoes = await _lerLista(prefs, 'ct_revisoes');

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
    final idsTopicos = topicos.map((t) => t['id'].toString()).toSet();
    final subtopicos = todosSubtopicos
        .where((s) => idsTopicos.contains((s['topicoId'] ?? '').toString()))
        .toList();

    final revisoes = todasRevisoes.where((r) {
      final tId = (r['topicoId'] ?? '').toString();
      final sId = (r['subtopId'] ?? '').toString();
      return idsTopicos.contains(tId) ||
          subtopicos.any((s) => s['id'].toString() == sId);
    }).toList();

    setState(() {
      _materias = materias;
      _topicos = topicos;
      _subtopicos = subtopicos;
      _revisoes = revisoes;
      _carregando = false;
    });
  }

  // ── Resolve nome/matéria a partir de topicoId/subtopId, igual getContextoRevisao ──
  Map<String, dynamic> _contexto(Map<String, dynamic> revisao) {
    final topicoId = revisao['topicoId']?.toString();
    final subtopId = revisao['subtopId']?.toString();
    Map<String, dynamic>? subtopico;
    Map<String, dynamic>? topico;
    if (subtopId != null && subtopId.isNotEmpty) {
      subtopico = _subtopicos.firstWhere(
        (s) => s['id'].toString() == subtopId,
        orElse: () => {},
      );
      if (subtopico.isEmpty) subtopico = null;
      final tId = subtopico?['topicoId']?.toString();
      if (tId != null) {
        topico = _topicos.firstWhere(
          (t) => t['id'].toString() == tId,
          orElse: () => {},
        );
        if (topico.isEmpty) topico = null;
      }
    } else if (topicoId != null && topicoId.isNotEmpty) {
      topico = _topicos.firstWhere(
        (t) => t['id'].toString() == topicoId,
        orElse: () => {},
      );
      if (topico.isEmpty) topico = null;
    }
    Map<String, dynamic>? materia;
    if (topico != null) {
      final mId = topico['materiaId']?.toString();
      materia = _materias.firstWhere(
        (m) => m['id'].toString() == mId,
        orElse: () => {},
      );
      if (materia.isEmpty) materia = null;
    }
    return {
      'nome': subtopico?['nome'] ?? topico?['nome'] ?? '—',
      'materiaNome': materia?['nome'] ?? '',
    };
  }

  String _hojeKey() => DateTime.now().toIso8601String().substring(0, 10);

  List<Map<String, dynamic>> get _pendentes =>
      _revisoes.where((r) => r['concluida'] != true).toList();
  List<Map<String, dynamic>> get _atrasadas =>
      _pendentes
          .where((r) => (r['data'] ?? '').toString().compareTo(_hojeKey()) < 0)
          .toList()
        ..sort(
          (a, b) => (a['data'] ?? '').toString().compareTo(
            (b['data'] ?? '').toString(),
          ),
        );
  List<Map<String, dynamic>> get _hoje => _pendentes
      .where((r) => (r['data'] ?? '').toString() == _hojeKey())
      .toList();
  List<Map<String, dynamic>> get _futuras =>
      _pendentes
          .where((r) => (r['data'] ?? '').toString().compareTo(_hojeKey()) > 0)
          .toList()
        ..sort(
          (a, b) => (a['data'] ?? '').toString().compareTo(
            (b['data'] ?? '').toString(),
          ),
        );

  Future<void> _salvarRevisoes() async {
    final prefs = await AppStorage.getInstance();
    final todasJson = prefs.getString('ct_revisoes');
    List<dynamic> todas = [];
    if (todasJson != null && todasJson.isNotEmpty) {
      try {
        final d = jsonDecode(todasJson);
        if (d is List) todas = d;
      } catch (e) {
        // Lista salva corrompida: recomeça de uma lista vazia — pior caso
        // é perder revisões já concluídas anteriormente salvas nesse campo.
        logErroTratado('TelaRevisoes._salvarRevisoes', e);
      }
    }
    // Substitui pelo id, ou adiciona se for nova.
    for (final r in _revisoes) {
      final idx = todas.indexWhere((x) => x is Map && x['id'] == r['id']);
      if (idx >= 0) {
        todas[idx] = r;
      } else {
        todas.add(r);
      }
    }
    await prefs.setString('ct_revisoes', jsonEncode(todas));
  }

  // Marca revisões pendentes do mesmo alvo (tópico/subtópico) como substituídas.
  void _substituirAnteriores(String? topicoId, String? subtopId) {
    for (final r in _revisoes) {
      if (r['concluida'] == true) continue;
      final mesmoAlvo =
          (r['topicoId']?.toString() ?? '') == (topicoId ?? '') &&
          (r['subtopId']?.toString() ?? '') == (subtopId ?? '');
      if (mesmoAlvo) {
        r['concluida'] = true;
        r['substituida'] = true;
        r['substituidaEm'] = _hojeKey();
      }
    }
  }

  Future<void> _agendarNova(
    String? topicoId,
    String? subtopId,
    String data,
  ) async {
    _substituirAnteriores(topicoId, subtopId);
    setState(() {
      _revisoes.add({
        'id': 'rev_${DateTime.now().microsecondsSinceEpoch}',
        'topicoId': topicoId,
        'subtopId': subtopId,
        'data': data,
        'concluida': false,
        'agendadaEm': _hojeKey(),
      });
    });
    await _salvarRevisoes();
  }

  Future<void> _concluir(
    Map<String, dynamic> revisao,
    String? proximaData,
  ) async {
    setState(() => revisao['concluida'] = true);
    if (proximaData != null) {
      await _agendarNova(
        revisao['topicoId']?.toString(),
        revisao['subtopId']?.toString(),
        proximaData,
      );
    } else {
      await _salvarRevisoes();
    }
  }

  Future<void> _adiar(Map<String, dynamic> revisao, String novaData) async {
    await _agendarNova(
      revisao['topicoId']?.toString(),
      revisao['subtopId']?.toString(),
      novaData,
    );
  }

  Future<void> _excluir(Map<String, dynamic> revisao) async {
    setState(() => _revisoes.removeWhere((r) => r['id'] == revisao['id']));
    final prefs = await AppStorage.getInstance();
    final todasJson = prefs.getString('ct_revisoes');
    List<dynamic> todas = [];
    if (todasJson != null && todasJson.isNotEmpty) {
      try {
        final d = jsonDecode(todasJson);
        if (d is List) todas = d;
      } catch (e) {
        // Lista salva corrompida: recomeça de uma lista vazia — a exclusão
        // segue em frente em vez de travar por causa de um cache inválido.
        logErroTratado('TelaRevisoes._excluir', e);
      }
    }
    todas.removeWhere((x) => x is Map && x['id'] == revisao['id']);
    await prefs.setString('ct_revisoes', jsonEncode(todas));
  }

  // ── Diálogo de escolha de data (5/7/15/30 dias ou customizada) ──
  Future<String?> _escolherData({required String titulo}) async {
    int selecionado = 5;
    final opcoes = [5, 7, 15, 30];
    DateTime? customizada;
    return showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          title: Text(titulo),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 8,
                children: opcoes.map((dias) {
                  final selecionadoAtual =
                      customizada == null && selecionado == dias;
                  return ChoiceChip(
                    label: Text('$dias dias'),
                    selected: selecionadoAtual,
                    onSelected: (_) => setStateDialog(() {
                      selecionado = dias;
                      customizada = null;
                    }),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_month, size: 16),
                label: Text(
                  customizada == null
                      ? 'Escolher data específica'
                      : 'Data: ${customizada!.day}/${customizada!.month}/${customizada!.year}',
                ),
                onPressed: () async {
                  final data = await showDatePicker(
                    context: context,
                    initialDate: DateTime.now(),
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 730)),
                  );
                  if (data != null) setStateDialog(() => customizada = data);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () {
                final data =
                    customizada ??
                    DateTime.now().add(Duration(days: selecionado));
                final key =
                    '${data.year.toString().padLeft(4, '0')}-${data.month.toString().padLeft(2, '0')}-${data.day.toString().padLeft(2, '0')}';
                Navigator.pop(context, key);
              },
              child: const Text('Confirmar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _abrirOpcoesRevisao(Map<String, dynamic> revisao) async {
    Widget opcoes(BuildContext context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: Icon(
              Icons.check_circle_outline,
              color: context.cores.sucesso,
            ),
            title: const Text('Revisei'),
            onTap: () => Navigator.pop(context, 'revisei'),
          ),
          ListTile(
            leading: const Icon(Icons.event_repeat),
            title: const Text('Adiar'),
            onTap: () => Navigator.pop(context, 'adiar'),
          ),
          ListTile(
            leading: const Icon(Icons.block),
            title: const Text('Não revisar mais'),
            onTap: () => Navigator.pop(context, 'parar'),
          ),
          ListTile(
            leading: Icon(Icons.delete_outline, color: context.cores.erro),
            title: const Text('Excluir'),
            onTap: () => Navigator.pop(context, 'excluir'),
          ),
        ],
      ),
    );
    final acao = usarLayoutDesktop()
        ? await showDialog<String>(
            context: context,
            builder: (context) =>
                Dialog(child: SizedBox(width: 360, child: opcoes(context))),
          )
        : await showModalBottomSheet<String>(context: context, builder: opcoes);

    if (acao == 'revisei') {
      final proximaData = await _escolherData(
        titulo: 'Quando revisar de novo?',
      );
      await _concluir(revisao, proximaData);
    } else if (acao == 'adiar') {
      final novaData = await _escolherData(titulo: 'Adiar para quando?');
      if (novaData != null) await _adiar(revisao, novaData);
    } else if (acao == 'parar') {
      await _concluir(revisao, null);
    } else if (acao == 'excluir') {
      await _excluir(revisao);
    }
  }

  Future<void> _abrirAgendarNova() async {
    if (_topicos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nenhum tópico cadastrado neste concurso ainda.'),
        ),
      );
      return;
    }
    String? topicoId = _topicos.first['id'].toString();
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          title: const Text('Agendar revisão'),
          content: DropdownButtonFormField<String>(
            initialValue: topicoId,
            isExpanded: true,
            items: _topicos.map((t) {
              final materiaNome = _materias.firstWhere(
                (m) => m['id'].toString() == (t['materiaId'] ?? '').toString(),
                orElse: () => {},
              )['nome'];
              return DropdownMenuItem(
                value: t['id'].toString(),
                child: Text(
                  '${t['nome']} ${materiaNome != null ? "($materiaNome)" : ""}',
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }).toList(),
            onChanged: (v) => setStateDialog(() => topicoId = v),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, {'topicoId': topicoId}),
              child: const Text('Próximo'),
            ),
          ],
        ),
      ),
    );
    if (data == null) return;
    final quando = await _escolherData(titulo: 'Revisar quando?');
    if (quando == null) return;
    await _agendarNova(data['topicoId'], null, quando);
  }

  @override
  Widget build(BuildContext context) {
    if (usarLayoutDesktop()) return _construirDesktop(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Revisões'),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: 'Atrasadas (${_atrasadas.length})'),
            Tab(text: 'Hoje (${_hoje.length})'),
            Tab(text: 'Futuras (${_futuras.length})'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: null,
        onPressed: _abrirAgendarNova,
        child: const Icon(Icons.add),
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _listaRevisoes(
                  _atrasadas,
                  corDestaque: context.cores.erro,
                  mostrarAtraso: true,
                ),
                _listaRevisoes(_hoje, corDestaque: context.cores.alerta),
                _listaRevisoes(_futuras, corDestaque: context.cores.marca),
              ],
            ),
    );
  }

  Widget _listaRevisoes(
    List<Map<String, dynamic>> lista, {
    required Color corDestaque,
    bool mostrarAtraso = false,
  }) {
    if (lista.isEmpty) {
      return const Center(
        child: Text('Nada por aqui.', style: TextStyle(color: Colors.grey)),
      );
    }
    return RefreshIndicator(
      onRefresh: _carregar,
      child: ListView.builder(
        padding: const EdgeInsets.all(12).copyWith(bottom: 40),
        itemCount: lista.length,
        itemBuilder: (context, index) {
          final revisao = lista[index];
          final ctx = _contexto(revisao);
          final dataStr = (revisao['data'] ?? '').toString();
          int diasAtraso = 0;
          if (mostrarAtraso && dataStr.length >= 10) {
            final data = DateTime.tryParse(dataStr);
            if (data != null) {
              diasAtraso = DateTime.now().difference(data).inDays;
            }
          }

          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              onTap: () => _abrirOpcoesRevisao(revisao),
              leading: CircleAvatar(
                backgroundColor: corDestaque.withValues(alpha: 0.15),
                child: Icon(Icons.refresh, color: corDestaque, size: 18),
              ),
              title: Text(
                ctx['nome'],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              subtitle: Text(
                mostrarAtraso && diasAtraso > 0
                    ? '${ctx['materiaNome']} • $diasAtraso dia(s) de atraso'
                    : '${ctx['materiaNome']} • ${_fmtData(dataStr)}',
                style: const TextStyle(fontSize: 11),
              ),
              trailing: const Icon(Icons.more_vert),
            ),
          );
        },
      ),
    );
  }

  String _fmtData(String iso) {
    if (iso.length < 10) return iso;
    final p = iso.substring(0, 10).split('-');
    return '${p[2]}/${p[1]}/${p[0]}';
  }
}

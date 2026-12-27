import '../app_theme.dart';
import 'package:flutter/material.dart';

import '../db/app_storage.dart';
import '../servicos/metas_service.dart';
import '../servicos/notificacoes/lembretes_service.dart';
import '../desktop/componentes_desktop.dart';
import '../desktop/layout_desktop.dart';

part 'tela_metas_desktop.dart';

/// Cadastro de metas diárias e semanais (issue #78).
class TelaMetas extends StatefulWidget {
  const TelaMetas({super.key});

  @override
  State<TelaMetas> createState() => _TelaMetasState();
}

class _TelaMetasState extends State<TelaMetas> {
  final _servico = MetasService();
  List<ProgressoMeta> _progresso = [];
  Map<String, String> _concursos = {};
  bool _carregando = true;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final s = await AppStorage.getInstance();
    final concursos = await s.lerListaJsonProtegida(
      'ct_concursos',
      origem: 'metas',
    );
    final p = await _servico.progressoAtual();
    if (!mounted) return;
    setState(() {
      _progresso = p;
      _concursos = {
        for (final c in concursos.whereType<Map>())
          c['id'].toString(): (c['nome'] ?? 'Concurso').toString(),
      };
      _carregando = false;
    });
  }

  Future<void> _editar([MetaEstudo? meta]) async {
    final r = await showDialog<MetaEstudo>(
      context: context,
      builder: (_) => _DialogoMeta(meta: meta, concursos: _concursos),
    );
    if (r == null) return;
    await _servico.salvar(r);
    await _carregar();
    await LembretesService.instancia.reagendar();
  }

  Widget _explicacao() => const Padding(
    padding: EdgeInsets.all(16),
    child: Text(
      'Horas vêm das sessões do cronômetro; questões, dos '
      'simulados e registros de questões; flashcards, das '
      'revisões. Cumprir todas as metas diárias conta o dia na '
      'sua sequência.',
    ),
  );

  Widget _linhaMeta(ProgressoMeta p) => ListTile(
    leading: Icon(
      p.cumprida ? Icons.check_circle : Icons.flag_outlined,
      color: p.cumprida ? context.cores.sucesso : null,
    ),
    title: Text('${p.meta.tipo.rotulo}: ${p.meta.descricao}'),
    subtitle: Text(
      '${_concursos[p.meta.concursoId] ?? 'Todos os concursos'}'
      ' · ${p.texto}',
    ),
    onTap: () => _editar(p.meta),
    trailing: IconButton(
      icon: const Icon(Icons.delete_outline),
      tooltip: 'Remover',
      onPressed: () async {
        await _servico.remover(p.meta.id);
        await _carregar();
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Metas'),
        actions: [
          if (usarLayoutDesktop())
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: FilledButton.icon(
                onPressed: () => _editar(),
                icon: const Icon(Icons.add),
                label: const Text('Nova meta'),
              ),
            ),
        ],
      ),
      floatingActionButton: usarLayoutDesktop()
          ? null
          : FloatingActionButton.extended(
              heroTag: null,
              onPressed: () => _editar(),
              icon: const Icon(Icons.add),
              label: const Text('Meta'),
            ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : usarLayoutDesktop()
          ? _corpoDesktop(_explicacao(), [
              for (final p in _progresso) _linhaMeta(p),
            ])
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                _explicacao(),
                for (final p in _progresso) _linhaMeta(p),
              ],
            ),
    );
  }
}

class _DialogoMeta extends StatefulWidget {
  const _DialogoMeta({this.meta, required this.concursos});

  final MetaEstudo? meta;
  final Map<String, String> concursos;

  @override
  State<_DialogoMeta> createState() => _DialogoMetaState();
}

class _DialogoMetaState extends State<_DialogoMeta> {
  late TipoMeta _tipo = widget.meta?.tipo ?? TipoMeta.horas;
  late PeriodoMeta _periodo = widget.meta?.periodo ?? PeriodoMeta.diaria;
  late String? _concurso = widget.meta?.concursoId;
  late final _alvo = TextEditingController(
    text: widget.meta == null
        ? '2'
        : (widget.meta!.alvo % 1 == 0
              ? widget.meta!.alvo.toInt().toString()
              : widget.meta!.alvo.toString()),
  );
  String? _erro;

  @override
  void dispose() {
    _alvo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.meta == null ? 'Nova meta' : 'Editar meta'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<TipoMeta>(
              initialValue: _tipo,
              decoration: const InputDecoration(labelText: 'O quê'),
              items: [
                for (final t in TipoMeta.values)
                  DropdownMenuItem(value: t, child: Text(t.rotulo)),
              ],
              onChanged: (v) => setState(() => _tipo = v ?? _tipo),
            ),
            DropdownButtonFormField<PeriodoMeta>(
              initialValue: _periodo,
              decoration: const InputDecoration(labelText: 'Período'),
              items: [
                for (final p in PeriodoMeta.values)
                  DropdownMenuItem(value: p, child: Text(p.rotulo)),
              ],
              onChanged: (v) => setState(() => _periodo = v ?? _periodo),
            ),
            TextField(
              controller: _alvo,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: _tipo == TipoMeta.horas
                    ? 'Horas (ex.: 1.5)'
                    : 'Quantidade',
                errorText: _erro,
              ),
            ),
            DropdownButtonFormField<String?>(
              initialValue: _concurso,
              decoration: const InputDecoration(labelText: 'Concurso'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Todos')),
                for (final e in widget.concursos.entries)
                  DropdownMenuItem(
                    value: e.key,
                    child: Text(e.value, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() => _concurso = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            final alvo = double.tryParse(_alvo.text.replaceAll(',', '.'));
            if (alvo == null || alvo <= 0 || alvo > 10000) {
              setState(() => _erro = 'Informe um número maior que zero');
              return;
            }
            Navigator.pop(
              context,
              MetaEstudo(
                id:
                    widget.meta?.id ??
                    'meta_${DateTime.now().microsecondsSinceEpoch}',
                tipo: _tipo,
                periodo: _periodo,
                alvo: alvo,
                concursoId: _concurso,
              ),
            );
          },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}

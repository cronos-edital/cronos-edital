import '../app_theme.dart';
import 'package:flutter/material.dart';

import '../agenda/agenda_service.dart';
import '../agenda/evento_concurso.dart';
import '../desktop/layout_desktop.dart';

part 'tela_eventos_concurso_desktop.dart';

/// Lista e edita os eventos de um concurso (issue #62). Com
/// [concursoId] vazio, gerencia os eventos pessoais (sem concurso).
class TelaEventosConcurso extends StatefulWidget {
  const TelaEventosConcurso({
    super.key,
    required this.concursoId,
    required this.nomeConcurso,
  });

  final String concursoId;
  final String nomeConcurso;

  @override
  State<TelaEventosConcurso> createState() => _TelaEventosConcursoState();
}

class _TelaEventosConcursoState extends State<TelaEventosConcurso> {
  List<EventoConcurso> _eventos = [];
  bool _carregando = true;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final todos = await AgendaService.eventos();
    if (!mounted) return;
    setState(() {
      _eventos = todos.where((e) => e.concursoId == widget.concursoId).toList()
        ..sort((a, b) => a.inicio.compareTo(b.inicio));
      _carregando = false;
    });
  }

  Future<void> _aposAlterar() => _carregar();

  Future<void> _editar([EventoConcurso? existente]) async {
    final resultado = await showDialog<EventoConcurso>(
      context: context,
      builder: (_) =>
          _DialogoEvento(concursoId: widget.concursoId, existente: existente),
    );
    if (resultado == null) return;
    await AgendaService.salvarEvento(resultado);
    await _aposAlterar();
  }

  Future<void> _remover(EventoConcurso e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remover evento?'),
        content: Text('"${e.titulo}" será removido.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await AgendaService.removerEvento(e.id);
    await _aposAlterar();
  }

  Future<void> _concluir(EventoConcurso evento, bool concluido) async {
    await AgendaService.salvarEvento(evento.copyWith(concluido: concluido));
    await _aposAlterar();
  }

  @override
  Widget build(BuildContext context) {
    final hoje = DateTime.now();
    final hojeDia = DateTime(hoje.year, hoje.month, hoje.day);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.concursoId.isEmpty
              ? 'Eventos pessoais'
              : 'Eventos — ${widget.nomeConcurso}',
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          if (usarLayoutDesktop())
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: FilledButton.icon(
                onPressed: () => _editar(),
                icon: const Icon(Icons.add),
                label: const Text('Novo evento'),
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
              label: const Text('Evento'),
            ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : _eventos.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Nenhum evento. Cadastre prazos de inscrição, isenção, '
                  'pagamento, gabarito e resultado para vê-los na Agenda e '
                  'receber lembretes.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : usarLayoutDesktop()
          ? _tabelaDesktop(context, hojeDia)
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: _eventos.length,
              itemBuilder: (context, i) {
                final e = _eventos[i];
                final atrasado = !e.concluido && e.data.isBefore(hojeDia);
                return ListTile(
                  leading: Checkbox(
                    value: e.concluido,
                    onChanged: (v) => _concluir(e, v ?? false),
                  ),
                  title: Text(
                    e.titulo,
                    style: TextStyle(
                      decoration: e.concluido
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  subtitle: Text(
                    '${_br(e.data)}${e.hora == null ? '' : ' às ${e.hora}'}'
                    ' · ${e.tipo.rotulo}${atrasado ? ' · vencido' : ''}',
                    style: TextStyle(
                      color: atrasado ? context.cores.erro : null,
                    ),
                  ),
                  onTap: () => _editar(e),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Remover',
                    onPressed: () => _remover(e),
                  ),
                );
              },
            ),
    );
  }
}

String _br(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/'
    '${d.month.toString().padLeft(2, '0')}/${d.year}';

class _DialogoEvento extends StatefulWidget {
  const _DialogoEvento({required this.concursoId, this.existente});

  final String concursoId;
  final EventoConcurso? existente;

  @override
  State<_DialogoEvento> createState() => _DialogoEventoState();
}

class _DialogoEventoState extends State<_DialogoEvento> {
  late TipoEvento _tipo = widget.existente?.tipo ?? TipoEvento.inscricaoFim;
  late final _titulo = TextEditingController(
    text: widget.existente?.titulo ?? '',
  );
  late final _nota = TextEditingController(text: widget.existente?.nota ?? '');
  late DateTime _data = widget.existente?.data ?? DateTime.now();
  late String? _hora = widget.existente?.hora;

  @override
  void dispose() {
    _titulo.dispose();
    _nota.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existente == null ? 'Novo evento' : 'Editar evento'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<TipoEvento>(
              initialValue: _tipo,
              decoration: const InputDecoration(labelText: 'Tipo'),
              items: [
                for (final t in TipoEvento.values)
                  DropdownMenuItem(value: t, child: Text(t.rotulo)),
              ],
              onChanged: (v) => setState(() => _tipo = v ?? _tipo),
            ),
            TextField(
              controller: _titulo,
              maxLength: 200,
              decoration: InputDecoration(
                labelText: 'Título (opcional)',
                hintText: _tipo.rotulo,
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: Text(_br(_data)),
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _data,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (d != null) setState(() => _data = d);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule),
              title: Text(_hora ?? 'Dia inteiro'),
              trailing: _hora == null
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      tooltip: 'Dia inteiro',
                      onPressed: () => setState(() => _hora = null),
                    ),
              onTap: () async {
                final t = await showTimePicker(
                  context: context,
                  initialTime: const TimeOfDay(hour: 9, minute: 0),
                );
                if (t != null) {
                  setState(
                    () => _hora =
                        '${t.hour.toString().padLeft(2, '0')}:'
                        '${t.minute.toString().padLeft(2, '0')}',
                  );
                }
              },
            ),
            TextField(
              controller: _nota,
              maxLines: 2,
              maxLength: 500,
              decoration: const InputDecoration(labelText: 'Anotação'),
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
            final titulo = _titulo.text.trim();
            final base =
                widget.existente ??
                EventoConcurso(
                  id: 'evento_${DateTime.now().microsecondsSinceEpoch}',
                  concursoId: widget.concursoId,
                  tipo: _tipo,
                  titulo: _tipo.rotulo,
                  data: _data,
                );
            Navigator.pop(
              context,
              base.copyWith(
                tipo: _tipo,
                titulo: titulo.isEmpty ? _tipo.rotulo : titulo,
                data: DateTime(_data.year, _data.month, _data.day),
                hora: _hora,
                limparHora: _hora == null,
                nota: _nota.text.trim(),
              ),
            );
          },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}

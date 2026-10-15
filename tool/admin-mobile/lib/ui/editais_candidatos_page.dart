import 'package:flutter/material.dart';

import 'admin_view_model.dart';

/// Fila de revisão dos editais achados pelo buscador automático. Pensada
/// pra ser usada no celular, com o administrador em trânsito: aprovar daqui
/// já publica no catálogo Premium -- não precisa estar no computador.
class EditaisCandidatosPage extends StatefulWidget {
  const EditaisCandidatosPage({super.key, required this.viewModel});

  final AdminViewModel viewModel;

  @override
  State<EditaisCandidatosPage> createState() => _EditaisCandidatosPageState();
}

class _EditaisCandidatosPageState extends State<EditaisCandidatosPage> {
  final _buscaController = TextEditingController();

  @override
  void dispose() {
    _buscaController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final busca = _buscaController.text.trim().toLowerCase();
    final todos = widget.viewModel.state.editaisCandidatos;
    final candidatos = busca.isEmpty
        ? todos
        : todos.where((candidato) {
            return <String>['titulo', 'resumo'].any(
              (campo) => ((candidato[campo] as String?) ?? '')
                  .toLowerCase()
                  .contains(busca),
            );
          }).toList();
    return RefreshIndicator(
      onRefresh: widget.viewModel.loadEditaisCandidatos,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 96),
        children: <Widget>[
          Text(
            'Fila de Editais',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 4),
          const Text(
            'Candidatos achados pelo buscador automático. Aprove para '
            'publicar no catálogo Premium.',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _buscaController,
            decoration: const InputDecoration(
              labelText: 'Buscar por título ou resumo',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          if (candidatos.isEmpty)
            _EmptyCandidatos(filtrado: busca.isNotEmpty)
          else
            ...candidatos.map(
              (candidato) => _CandidatoCard(
                candidato: candidato,
                viewModel: widget.viewModel,
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptyCandidatos extends StatelessWidget {
  const _EmptyCandidatos({this.filtrado = false});

  final bool filtrado;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48),
    child: Center(
      child: Text(
        filtrado
            ? 'Nenhum candidato corresponde à busca.'
            : 'Nenhum candidato pendente no momento.',
      ),
    ),
  );
}

class _CandidatoCard extends StatefulWidget {
  const _CandidatoCard({required this.candidato, required this.viewModel});

  final Map<String, Object?> candidato;
  final AdminViewModel viewModel;

  @override
  State<_CandidatoCard> createState() => _CandidatoCardState();
}

class _CandidatoCardState extends State<_CandidatoCard> {
  late final TextEditingController _tituloController;
  late final TextEditingController _orgaoController;
  bool _enviando = false;

  @override
  void initState() {
    super.initState();
    _tituloController = TextEditingController(
      text: widget.candidato['titulo'] as String? ?? '',
    );
    _orgaoController = TextEditingController(
      text: widget.candidato['orgao'] as String? ?? '',
    );
  }

  @override
  void dispose() {
    _tituloController.dispose();
    _orgaoController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.candidato['id'] as int?;
    final fonte = widget.candidato['fonte'] as String? ?? '';
    final resumo = widget.candidato['resumo'] as String?;
    final linkFonte = widget.candidato['link_fonte'] as String?;

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const CircleAvatar(child: Icon(Icons.rss_feed_outlined)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _tituloController.text,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (fonte.isNotEmpty) Chip(label: Text(fonte)),
              ],
            ),
            if (resumo != null && resumo.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              Text(resumo, maxLines: 3, overflow: TextOverflow.ellipsis),
            ],
            if (linkFonte != null && linkFonte.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                linkFonte,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 16),
            TextField(
              controller: _tituloController,
              enabled: !_enviando,
              decoration: const InputDecoration(
                labelText: 'Título final do edital',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _orgaoController,
              enabled: !_enviando,
              decoration: const InputDecoration(
                labelText: 'Órgão',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: id == null || _enviando
                        ? null
                        : () => _rejeitar(id),
                    icon: const Icon(Icons.close),
                    label: const Text('Rejeitar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed:
                        id == null ||
                            _enviando ||
                            _tituloController.text.trim().isEmpty
                        ? null
                        : () => _aprovar(id),
                    icon: const Icon(Icons.check),
                    label: const Text('Aprovar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _aprovar(int id) async {
    setState(() => _enviando = true);
    await widget.viewModel.aprovarCandidatoEdital(
      id,
      titulo: _tituloController.text.trim(),
      orgao: _orgaoController.text.trim(),
    );
    if (mounted) setState(() => _enviando = false);
  }

  Future<void> _rejeitar(int id) async {
    setState(() => _enviando = true);
    await widget.viewModel.rejeitarCandidatoEdital(id);
    if (mounted) setState(() => _enviando = false);
  }
}

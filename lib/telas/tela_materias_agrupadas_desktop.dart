part of 'tela_materias_agrupadas.dart';

/// Matérias no computador: concursos à esquerda, matérias do escolhido em
/// grade à direita.
extension _MateriasDesktop on _TelaMateriasAgrupadasState {
  Widget _construirDesktop(BuildContext context) {
    final ids = _materiasAgrupadas.keys.toList();
    final selecionado = ids.contains(_concursoAberto)
        ? _concursoAberto
        : ids.firstOrNull;
    final conteudo = selecionado == null
        ? null
        : _materiasAgrupadas[selecionado];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Matérias'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Recarregar',
            onPressed: _carregarDados,
          ),
        ],
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : DoisPaineis(
              lateral: ListView(
                padding: const EdgeInsets.all(8),
                children: [
                  ListTile(
                    leading: const Icon(Icons.link),
                    title: const Text('Sugestões de vínculo'),
                    trailing: Text('${_gruposSimilares.length}'),
                    selected: _verSugestoes,
                    onTap: () => _atualizar(() => _verSugestoes = true),
                  ),
                  const Divider(),
                  for (final id in ids)
                    ListTile(
                      title: Text(_materiasAgrupadas[id]!.concursoNome),
                      subtitle: Text(_materiasAgrupadas[id]!.banca),
                      trailing: Text(
                        '${_materiasAgrupadas[id]!.materias.length}',
                      ),
                      selected: !_verSugestoes && id == selecionado,
                      onTap: () => _atualizar(() {
                        _verSugestoes = false;
                        _concursoAberto = id;
                      }),
                    ),
                ],
              ),
              principal: _verSugestoes
                  ? _gruposSimilares.isEmpty
                        ? _construirAbaSugestoesVinculo()
                        : Column(
                            children: [
                              _construirAcoesGerais(),
                              Expanded(
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.all(16),
                                  child: GradeCartoes(
                                    larguraMinima: 440,
                                    children: [
                                      for (final grupo in _gruposSimilares)
                                        _construirCardSugestao(grupo),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          )
                  : conteudo == null
                  ? _construirAbaTodasMaterias()
                  : SingleChildScrollView(
                      key: ValueKey(selecionado),
                      padding: const EdgeInsets.all(8),
                      child: GradeCartoes(
                        espaco: 0,
                        children: [
                          for (final materia in conteudo.materias)
                            _construirItemMateria(materia, conteudo),
                        ],
                      ),
                    ),
            ),
    );
  }
}

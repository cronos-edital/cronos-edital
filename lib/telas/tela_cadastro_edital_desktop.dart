part of 'tela_cadastro_edital.dart';

/// Cadastro no computador: formulário inteiro numa página, sem passo a passo.
extension _CadastroDesktop on _TelaCadastroEditalState {
  Widget _construirDesktop(BuildContext context) {
    final emEdicao = widget._emEdicao;
    Widget secao(String titulo, Widget conteudo) => Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(titulo, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            conteudo,
          ],
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(emEdicao ? 'Editar Edital' : 'Cadastrar Edital'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: FilledButton.icon(
              onPressed: _salvando ? null : _salvarEdital,
              icon: const Icon(Icons.check),
              label: Text(emEdicao ? 'Salvar alterações' : 'Salvar'),
            ),
          ),
        ],
      ),
      body: LarguraMaxima(
        largura: 1200,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              if (!emEdicao) ...[secao('Como cadastrar', _camposModo())],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        secao('Informações gerais', _camposGerais()),
                        secao('Data da prova', _camposData()),
                        secao(
                          'Resumo',
                          ListenableBuilder(
                            listenable: Listenable.merge([
                              _nomeController,
                              _bancaController,
                            ]),
                            builder: (_, _) => _resumo(emEdicao),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_mostraImportacao) ...[
                    const SizedBox(width: 16),
                    Expanded(
                      child: secao(
                        emEdicao ? 'Adicionar matérias' : 'Importar edital',
                        _camposImportacao(),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

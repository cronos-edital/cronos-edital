part of 'tela_banco_questoes.dart';

/// Banco de questões no computador: filtros e cadernos sempre visíveis à
/// esquerda, questões à direita.
extension _BancoQuestoesDesktop on _TelaBancoQuestoesState {
  Widget _construirDesktop(BuildContext context) {
    TextButton acao(IconData icone, String rotulo, VoidCallback aoTocar) =>
        TextButton.icon(
          onPressed: aoTocar,
          style: TextButton.styleFrom(foregroundColor: Colors.white),
          icon: Icon(icone),
          label: Text(rotulo),
        );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Banco de Questões'),
        actions: [
          acao(Icons.file_upload_outlined, 'Importar', _importarQuestoes),
          acao(Icons.backup_outlined, 'Criar backup', _criarEOferecerBackup),
          acao(Icons.restore, 'Restaurar', _restaurarBackup),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: FilledButton.icon(
              onPressed: _abrirFormularioNovaQuestao,
              icon: const Icon(Icons.add),
              label: const Text('Nova questão'),
            ),
          ),
        ],
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : DoisPaineis(
              larguraLateral: 340,
              lateral: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _filtros(),
                  const SizedBox(height: 16),
                  ..._cadernosSalvos(context),
                ],
              ),
              principal: LarguraMaxima(
                largura: 960,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: _listaDeQuestoes(context),
                ),
              ),
            ),
    );
  }
}

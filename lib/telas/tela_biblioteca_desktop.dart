part of 'tela_biblioteca.dart';

const _tiposBiblioteca = [
  ('Todos', Icons.all_inclusive),
  ('PDFs', Icons.picture_as_pdf),
  ('EPUBs', Icons.book),
  ('Notas', Icons.note),
  ('Vídeos', Icons.smart_display),
  ('Links', Icons.language),
];

/// Biblioteca no computador: tipos à esquerda, recursos em grade.
extension _BibliotecaDesktop on _TelaBibliotecaState {
  Widget _construirDesktop(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Minha Biblioteca'),
        actions: [
          _menuAdicionar(
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Icon(Icons.add),
                  SizedBox(width: 8),
                  Text('Adicionar'),
                ],
              ),
            ),
          ),
        ],
      ),
      body: DoisPaineis(
        larguraLateral: 220,
        lateral: ListView(
          padding: const EdgeInsets.all(8),
          children: [
            for (var i = 0; i < _tiposBiblioteca.length; i++)
              ListTile(
                leading: Icon(_tiposBiblioteca[i].$2),
                title: Text(_tiposBiblioteca[i].$1),
                selected: _tabController.index == i,
                onTap: () {
                  _atualizar(() => _tabController.index = i);
                  _carregarRecursos();
                },
              ),
          ],
        ),
        principal: _corpoPastas(context, grade: true),
      ),
    );
  }
}

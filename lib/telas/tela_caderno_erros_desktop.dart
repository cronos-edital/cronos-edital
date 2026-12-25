part of 'tela_caderno_erros.dart';

/// Caderno de erros no computador: filtros fixos à esquerda.
extension _CadernoErrosDesktop on _TelaCadernoErrosState {
  Widget _corpoDesktop(
    BuildContext context,
    List<Widget> filtros,
    Widget situacao,
    Widget lista,
  ) {
    return DoisPaineis(
      larguraLateral: 300,
      lateral: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Situação', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          situacao,
          const SizedBox(height: 20),
          Text('Filtros', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: filtros),
        ],
      ),
      principal: LarguraMaxima(largura: 960, child: lista),
    );
  }
}

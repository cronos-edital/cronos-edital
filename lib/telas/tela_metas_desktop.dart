part of 'tela_metas.dart';

/// Metas no computador: um cartão por meta, em grade.
extension _MetasDesktop on _TelaMetasState {
  Widget _corpoDesktop(Widget explicacao, List<Widget> metas) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        explicacao,
        GradeCartoes(children: [for (final meta in metas) Card(child: meta)]),
      ],
    );
  }
}

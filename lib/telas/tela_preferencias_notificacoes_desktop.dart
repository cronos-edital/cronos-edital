part of 'tela_preferencias_notificacoes.dart';

/// Notificações no computador: ajustes à esquerda, próximos lembretes ao lado.
extension _NotificacoesDesktop on _TelaPreferenciasNotificacoesState {
  Widget _corpoDesktop(List<Widget> ajustes, Widget proximos) {
    return DoisPaineis(
      lateralADireita: true,
      larguraLateral: 380,
      principal: LarguraMaxima(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: ajustes,
        ),
      ),
      lateral: SingleChildScrollView(child: proximos),
    );
  }
}

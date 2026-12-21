import 'package:flutter/material.dart';

import '../telas/tela_pagina_legal.dart';

/// Páginas públicas exigidas pela LGPD e pela loja (#49).
///
/// Sem conta de usuário (app 100% local, sem login/assinatura), não há
/// "Excluir conta" -- só o que a loja exige de qualquer app: política de
/// privacidade e termos de uso. Mostrados como texto local no próprio
/// app (sem depender de nenhum domínio externo) desde a virada pra
/// código aberto (#open-source).
class LinksLegais extends StatelessWidget {
  const LinksLegais({super.key});

  void _abrir(BuildContext context, String titulo, String corpo) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TelaPaginaLegal(titulo: titulo, corpo: corpo),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        TextButton(
          onPressed: () =>
              _abrir(context, 'Privacidade', TelaPaginaLegal.privacidade),
          child: const Text('Privacidade'),
        ),
        TextButton(
          onPressed: () =>
              _abrir(context, 'Termos de uso', TelaPaginaLegal.termos),
          child: const Text('Termos de uso'),
        ),
      ],
    );
  }
}

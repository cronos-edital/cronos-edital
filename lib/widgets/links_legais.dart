import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Páginas públicas exigidas pela LGPD e pela loja (#49).
///
/// Sem conta de usuário (app 100% local, sem login/assinatura), não há mais
/// "Excluir conta" — só o que a loja exige de qualquer app: política de
/// privacidade e termos de uso. TODO: trocar para a página definitiva
/// quando o domínio atual (ligado ao backend que será desligado) sair do ar.
const String kPaginaLegalBaseUrl = 'https://api.tapiocageek.com.br';
const Map<String, String> kPaginasLegais = <String, String>{
  'Privacidade': '$kPaginaLegalBaseUrl/privacidade',
  'Termos de uso': '$kPaginaLegalBaseUrl/termos',
};

class LinksLegais extends StatelessWidget {
  const LinksLegais({super.key, this.abrir});

  /// Substituível nos testes.
  final Future<bool> Function(Uri uri)? abrir;

  Future<void> _abrir(BuildContext context, String url) async {
    final mensageiro = ScaffoldMessenger.maybeOf(context);
    var abriu = false;
    try {
      abriu =
          await (abrir ??
              (uri) => launchUrl(uri, mode: LaunchMode.externalApplication))(
            Uri.parse(url),
          );
    } on Exception {
      abriu = false;
    }
    if (!abriu) {
      mensageiro?.showSnackBar(SnackBar(content: Text('Acesse $url')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        for (final pagina in kPaginasLegais.entries)
          TextButton(
            onPressed: () => _abrir(context, pagina.value),
            child: Text(pagina.key),
          ),
      ],
    );
  }
}

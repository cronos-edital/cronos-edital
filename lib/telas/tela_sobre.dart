import '../app_theme.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../widgets/links_legais.dart';
import '../desktop/componentes_desktop.dart';
import '../desktop/layout_desktop.dart';

/// Tela "Sobre" (#open-source): identifica o app, pede apoio de quem
/// quiser (sem travar nada) e reúne os links legais exigidos pela loja.
class TelaSobre extends StatefulWidget {
  const TelaSobre({super.key});

  @override
  State<TelaSobre> createState() => _TelaSobreState();
}

class _TelaSobreState extends State<TelaSobre> {
  String _versao = '';

  @override
  void initState() {
    super.initState();
    _carregarVersao();
  }

  Future<void> _carregarVersao() async {
    final info = await PackageInfo.fromPlatform();
    if (mounted) {
      setState(() => _versao = '${info.version}+${info.buildNumber}');
    }
  }

  Widget _corpo() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text(
        'Cronos Edital',
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
      ),
      if (_versao.isNotEmpty)
        Text(
          'Versão $_versao',
          style: const TextStyle(color: Colors.grey, fontSize: 12),
        ),
      const SizedBox(height: 16),
      const Text(
        'App gratuito e de código aberto para organizar seus estudos '
        'de concurso público: cadastre seus próprios editais, '
        'acompanhe matérias e tópicos, monte simulados com suas '
        'questões e estude com flashcards.',
      ),
      const SizedBox(height: 24),
      Card(
        color: context.cores.marca.withValues(alpha: 0.06),
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.favorite_outline, color: context.cores.erro),
                  SizedBox(width: 8),
                  Text(
                    'Apoie o projeto',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Este app é mantido de graça, sem anúncios e sem '
                'nenhum recurso pago. O código é aberto -- se ele te '
                'ajudou nos estudos, você pode contribuir dando uma '
                'estrela no repositório, reportando bugs, sugerindo '
                'melhorias ou mandando um PR. Toda ajuda é bem-vinda, '
                'mas o app continua 100% funcional sem isso.',
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 24),
      const LinksLegais(),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sobre')),
      body: usarLayoutDesktop()
          ? LarguraMaxima(largura: 720, child: _corpo())
          : _corpo(),
    );
  }
}

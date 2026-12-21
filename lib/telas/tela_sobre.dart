import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../widgets/links_legais.dart';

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sobre')),
      body: ListView(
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
            color: Colors.blueAccent.withValues(alpha: 0.06),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: const [
                      Icon(Icons.favorite_outline, color: Colors.redAccent),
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
                    'nenhum recurso pago. Se ele te ajudou nos estudos e '
                    'você quiser contribuir com o projeto, toda ajuda é '
                    'bem-vinda -- mas o app continua 100% funcional sem '
                    'isso.',
                  ),
                  // TODO: colocar a chave Pix/link de apoio definitivo
                  // (GitHub Sponsors, Pix, etc.) antes do lançamento.
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          const LinksLegais(),
        ],
      ),
    );
  }
}

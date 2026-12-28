import 'package:flutter/material.dart';

import 'seletor_tema.dart';
import 'tela_biblioteca.dart';
import 'tela_materias_agrupadas.dart';
import 'tela_metas.dart';
import 'tela_preferencias_notificacoes.dart';
import 'tela_sincronizacao.dart';
import 'tela_sobre.dart';

/// Aba "Mais" da barra inferior: telas secundarias e preferencias.
class TelaMais extends StatelessWidget {
  const TelaMais({super.key});

  void _abrir(BuildContext context, Widget tela) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => tela));
  }

  @override
  Widget build(BuildContext context) {
    final itens = <_ItemMais>[
      _ItemMais(
        Icons.school_outlined,
        'Matérias',
        'Todas as matérias dos seus editais',
        () => _abrir(context, const TelaMateriasAgrupadas()),
      ),
      _ItemMais(
        Icons.menu_book_outlined,
        'Minha biblioteca',
        'PDFs, EPUBs e materiais de estudo',
        () => _abrir(context, const TelaBiblioteca()),
      ),
      _ItemMais(
        Icons.emoji_events_outlined,
        'Metas',
        'Metas diárias e semanais de estudo',
        () => _abrir(context, const TelaMetas()),
      ),
      _ItemMais(
        Icons.notifications_none,
        'Notificações',
        'Lembretes de estudo e revisões',
        () => _abrir(context, const TelaPreferenciasNotificacoes()),
      ),
      _ItemMais(
        Icons.sync,
        'Sincronização',
        'Google Drive: celular e computador',
        () => _abrir(context, const TelaSincronizacao()),
      ),
      _ItemMais(
        Icons.brightness_6_outlined,
        'Tema',
        'Automático, claro ou escuro',
        () => abrirSeletorDeTema(context),
      ),
      _ItemMais(
        Icons.info_outline,
        'Sobre',
        'Versão, licenças e links',
        () => _abrir(context, const TelaSobre()),
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Mais')),
      body: ListView.separated(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: itens.length,
        separatorBuilder: (_, _) => const Divider(height: 1, indent: 72),
        itemBuilder: (context, i) {
          final item = itens[i];
          return ListTile(
            leading: Icon(item.icone),
            title: Text(item.titulo),
            subtitle: Text(item.descricao),
            trailing: const Icon(Icons.chevron_right),
            onTap: item.aoTocar,
          );
        },
      ),
    );
  }
}

class _ItemMais {
  const _ItemMais(this.icone, this.titulo, this.descricao, this.aoTocar);

  final IconData icone;
  final String titulo;
  final String descricao;
  final VoidCallback aoTocar;
}

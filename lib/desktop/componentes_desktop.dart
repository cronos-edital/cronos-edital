import 'package:flutter/material.dart';

/// Centraliza conteúdo de leitura para não atravessar a janela inteira.
class LarguraMaxima extends StatelessWidget {
  const LarguraMaxima({super.key, required this.child, this.largura = 860});

  final Widget child;
  final double largura;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: largura),
      child: child,
    ),
  );
}

/// Grade de cartões com altura livre: quantas colunas couberem.
class GradeCartoes extends StatelessWidget {
  const GradeCartoes({
    super.key,
    required this.children,
    this.larguraMinima = 360,
    this.espaco = 12,
  });

  final List<Widget> children;
  final double larguraMinima;
  final double espaco;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, limites) {
        final colunas = (limites.maxWidth / larguraMinima).floor().clamp(1, 4);
        final largura =
            (limites.maxWidth - espaco * (colunas - 1)) / colunas - 0.01;
        return Wrap(
          spacing: espaco,
          runSpacing: espaco,
          children: [
            for (final child in children)
              SizedBox(key: child.key, width: largura, child: child),
          ],
        );
      },
    );
  }
}

/// Painel fixo à esquerda (filtros, índice) e área de trabalho à direita.
class DoisPaineis extends StatelessWidget {
  const DoisPaineis({
    super.key,
    required this.lateral,
    required this.principal,
    this.larguraLateral = 320,
    this.lateralADireita = false,
  });

  final Widget lateral;
  final Widget principal;
  final double larguraLateral;
  final bool lateralADireita;

  @override
  Widget build(BuildContext context) {
    final partes = [
      SizedBox(width: larguraLateral, child: lateral),
      const VerticalDivider(width: 1),
      Expanded(child: principal),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: lateralADireita ? partes.reversed.toList() : partes,
    );
  }
}

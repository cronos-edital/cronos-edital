import 'package:flutter/material.dart';

/// "Deslizar com profundidade": a tela nova entra pela direita enquanto a
/// anterior recua e perde opacidade. Vale para toda `MaterialPageRoute`.
class TransicaoProfundidade extends PageTransitionsBuilder {
  const TransicaoProfundidade();

  /// Fundo pintado atrás da tela que recua, para que ela esmaeça sobre a cor
  /// do tema, e não sobre preto.
  static const chaveFundo = Key('fundo-transicao-profundidade');

  static const _duracao = Duration(milliseconds: 420);

  @override
  Duration get transitionDuration => _duracao;

  @override
  Duration get reverseTransitionDuration => _duracao;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // "Remover animações" nas configurações de acessibilidade do aparelho.
    if (MediaQuery.disableAnimationsOf(context)) return child;

    return _Profundidade(
      entrada: animation,
      recuo: secondaryAnimation,
      child: child,
    );
  }
}

class _Profundidade extends StatefulWidget {
  const _Profundidade({
    required this.entrada,
    required this.recuo,
    required this.child,
  });

  final Animation<double> entrada;
  final Animation<double> recuo;
  final Widget child;

  @override
  State<_Profundidade> createState() => _ProfundidadeState();
}

class _ProfundidadeState extends State<_Profundidade> {
  static const _curva = Cubic(.2, .8, .2, 1);

  late CurvedAnimation _entrada = _suavizar(widget.entrada);
  late CurvedAnimation _recuo = _suavizar(widget.recuo);

  // A curva é espelhada na volta: o movimento começa rápido nos dois sentidos.
  static CurvedAnimation _suavizar(Animation<double> animacao) =>
      CurvedAnimation(
        parent: animacao,
        curve: _curva,
        reverseCurve: _curva.flipped,
      );

  @override
  void didUpdateWidget(_Profundidade anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.entrada != widget.entrada) {
      _entrada.dispose();
      _entrada = _suavizar(widget.entrada);
    }
    if (anterior.recuo != widget.recuo) {
      _recuo.dispose();
      _recuo = _suavizar(widget.recuo);
    }
  }

  @override
  void dispose() {
    _entrada.dispose();
    _recuo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fundo = Theme.of(context).scaffoldBackgroundColor;
    final tela = FadeTransition(
      opacity: _recuo.drive(Tween<double>(begin: 1, end: 0.4)),
      child: SlideTransition(
        position: _recuo.drive(
          Tween(begin: Offset.zero, end: const Offset(-0.28, 0)),
        ),
        child: SlideTransition(
          position: _entrada.drive(
            Tween(begin: const Offset(1, 0), end: Offset.zero),
          ),
          // Evita redesenhar o conteúdo da tela a cada quadro do movimento.
          child: RepaintBoundary(child: widget.child),
        ),
      ),
    );

    return AnimatedBuilder(
      animation: widget.recuo,
      child: tela,
      builder: (context, tela) => widget.recuo.isDismissed
          ? tela!
          : ColoredBox(
              key: TransicaoProfundidade.chaveFundo,
              color: fundo,
              child: tela,
            ),
    );
  }
}

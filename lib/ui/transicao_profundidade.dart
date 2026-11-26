import 'package:flutter/material.dart';

/// "Deslizar com profundidade": a tela nova entra pela direita enquanto a
/// anterior recua e perde opacidade. Vale para toda `MaterialPageRoute`.
class TransicaoProfundidade extends PageTransitionsBuilder {
  const TransicaoProfundidade();

  static const _duracao = Duration(milliseconds: 420);
  static const _curva = Cubic(.2, .8, .2, 1);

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

    final curva = CurveTween(curve: _curva);
    return FadeTransition(
      opacity: secondaryAnimation.drive(
        Tween<double>(begin: 1, end: 0.4).chain(curva),
      ),
      child: SlideTransition(
        position: secondaryAnimation.drive(
          Tween(begin: Offset.zero, end: const Offset(-0.28, 0)).chain(curva),
        ),
        child: SlideTransition(
          position: animation.drive(
            Tween(begin: const Offset(1, 0), end: Offset.zero).chain(curva),
          ),
          child: child,
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/app_theme.dart';
import 'package:tracker_editais/ui/transicao_profundidade.dart';

Future<void> abrir(WidgetTester tester, {bool semAnimacao = false}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: semAnimacao),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          key: const Key('inicio'),
          body: TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const Scaffold(key: Key('destino')),
              ),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pump();
}

double esquerda(WidgetTester tester, String chave) =>
    tester.getTopLeft(find.byKey(Key(chave))).dx;

void main() {
  testWidgets('tela nova entra pela direita e a anterior recua', (
    tester,
  ) async {
    await abrir(tester);
    await tester.pump(const Duration(milliseconds: 100));
    expect(esquerda(tester, 'destino'), greaterThan(0));
    expect(esquerda(tester, 'inicio'), lessThan(0));
    expect(esquerda(tester, 'inicio'), greaterThanOrEqualTo(-0.28 * 800));
    await tester.pumpAndSettle();
    expect(esquerda(tester, 'destino'), 0);
  });

  testWidgets('respeita a opção de remover animações', (tester) async {
    await abrir(tester, semAnimacao: true);
    await tester.pump(const Duration(milliseconds: 50));
    expect(esquerda(tester, 'destino'), 0);
  });

  testWidgets('voltar no meio da animação restaura a tela anterior', (
    tester,
  ) async {
    await abrir(tester);
    await tester.pump(const Duration(milliseconds: 100));
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('destino')), findsNothing);
    expect(esquerda(tester, 'inicio'), 0);
  });

  testWidgets('ao voltar, a tela sai logo no começo do movimento', (
    tester,
  ) async {
    await abrir(tester);
    await tester.pumpAndSettle();
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(esquerda(tester, 'destino'), greaterThan(0.5 * 800));
    await tester.pumpAndSettle();
  });

  testWidgets('só a tela que recua ganha fundo da cor do tema', (tester) async {
    await abrir(tester);
    await tester.pump(const Duration(milliseconds: 100));
    final fundo = find.byKey(TransicaoProfundidade.chaveFundo);
    expect(fundo, findsOneWidget);
    expect(
      tester.widget<ColoredBox>(fundo).color,
      AppTheme.light.scaffoldBackgroundColor,
    );
    expect(
      find.descendant(of: fundo, matching: find.byKey(const Key('inicio'))),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
  });

  test('duração de 420 ms em todas as plataformas', () {
    for (final plataforma in TargetPlatform.values) {
      final builder = AppTheme.dark.pageTransitionsTheme.builders[plataforma];
      expect(builder, isA<TransicaoProfundidade>());
      expect(builder!.transitionDuration, const Duration(milliseconds: 420));
    }
  });
}

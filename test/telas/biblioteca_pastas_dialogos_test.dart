import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'biblioteca_suporte.dart';

void main() {
  configurarBiblioteca();

  testWidgets('criar e renomear pasta pelos diálogos, sem erro', (
    tester,
  ) async {
    await semear(
      tester,
      pastas: [
        {'id': 'p1', 'nome': 'Direito'},
      ],
    );
    await abrirBiblioteca(tester);

    // Renomear Direito -> Penal.
    final menu = tester.widget<PopupMenuButton<String>>(
      find
          .descendant(
            of: find.widgetWithText(ListTile, 'Direito'),
            matching: find.byType(PopupMenuButton<String>),
          )
          .first,
    );
    menu.onSelected!('renomear');
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField).last, 'Penal');
    await tester.tap(find.text('Salvar'));
    // Fechar o diálogo anima por ~200 ms: o controlador do campo não pode
    // ser descartado antes disso (erro "_dependents.isEmpty" no aparelho).
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));
    await esperar(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Penal'), findsOneWidget);
    expect(find.text('Direito'), findsNothing);

    // Criar uma pasta nova pelo menu "+".
    menuAdicionar(tester).onSelected!('pasta');
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField).last, 'Civil');
    await tester.tap(find.text('Salvar'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));
    await esperar(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Civil'), findsOneWidget);
    expect(find.text('Penal'), findsOneWidget);
  });
}

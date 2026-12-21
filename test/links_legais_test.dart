import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/widgets/links_legais.dart';

void main() {
  testWidgets('abre as páginas legais no site oficial do GitHub Pages', (
    tester,
  ) async {
    final abertas = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LinksLegais(
            abrir: (uri) async {
              abertas.add(uri);
              return uri.path != '/termos.html';
            },
          ),
        ),
      ),
    );

    for (final rotulo in kPaginasLegais.keys) {
      await tester.tap(find.text(rotulo));
      await tester.pump();
    }

    expect(abertas.map((uri) => uri.toString()), kPaginasLegais.values);
    expect(abertas.map((uri) => uri.host).toSet(), {'cronos-edital.github.io'});
    expect(find.textContaining('/termos.html'), findsOneWidget);
  });
}

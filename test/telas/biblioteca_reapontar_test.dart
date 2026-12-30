import 'package:cronos_edital/servicos/fonte_documentos.dart';
import 'package:flutter_test/flutter_test.dart';

import 'biblioteca_suporte.dart';

void main() {
  configurarBiblioteca();

  testWidgets('item apontado cujo arquivo sumiu oferece reapontar', (
    tester,
  ) async {
    await semear(
      tester,
      recursos: [pdf('r1', 'Resumo.pdf', uri: 'content://docs/a/1')],
    );
    fonte.proximaEscolha = [
      const DocumentoApontado(
        uri: 'content://novo',
        nome: 'Resumo.pdf',
        tamanho: 100,
      ),
    ];
    await abrirBiblioteca(tester);
    menuDoItem(tester).onSelected!('abrir');
    await esperar(tester);
    expect(find.textContaining('não encontrado'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Reapontar'));
    await esperar(tester);

    final r = recursosSalvos().single as Map;
    expect(r['caminhoLocal'], 'content://novo');
  });
}

import 'package:cronos_edital/servicos/fonte_documentos.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'biblioteca_suporte.dart';

// Testes que só LEEM o armazenamento. Os que gravam ficam em arquivos
// próprios (um armazenamento novo por arquivo).
void main() {
  configurarBiblioteca();

  testWidgets('navega por pastas e subpastas com caminho no topo', (
    tester,
  ) async {
    await semear(
      tester,
      pastas: [
        {'id': 'p1', 'nome': 'Direito'},
        {'id': 'p2', 'nome': 'Constitucional', 'paiId': 'p1'},
      ],
      recursos: [
        pdf('r1', 'Raiz.pdf'),
        pdf('r2', 'Dentro.pdf', pasta: 'p1'),
        pdf('r3', 'Fundo.pdf', pasta: 'p2'),
      ],
    );
    await abrirBiblioteca(tester);

    expect(find.text('Direito'), findsOneWidget);
    expect(find.text('Raiz.pdf'), findsOneWidget);
    expect(find.text('Dentro.pdf'), findsNothing);

    await tester.tap(find.text('Direito'));
    await esperar(tester);
    expect(find.text('Dentro.pdf'), findsOneWidget);
    expect(find.text('Constitucional'), findsOneWidget);
    expect(find.text('Raiz.pdf'), findsNothing);

    await tester.tap(find.text('Constitucional'));
    await esperar(tester);
    expect(find.text('Fundo.pdf'), findsOneWidget);
    expect(find.byKey(const Key('caminho-pastas')), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('caminho-pastas')),
        matching: find.text('Biblioteca'),
      ),
    );
    await esperar(tester);
    expect(find.text('Raiz.pdf'), findsOneWidget);
    expect(find.text('Fundo.pdf'), findsNothing);
  });

  testWidgets('a busca encontra itens em qualquer pasta', (tester) async {
    await semear(
      tester,
      pastas: [
        {'id': 'p1', 'nome': 'Direito'},
      ],
      recursos: [pdf('r2', 'Dentro.pdf', pasta: 'p1')],
    );
    await abrirBiblioteca(tester);
    await tester.enterText(find.byType(TextField).first, 'Dentro');
    await esperar(tester);
    expect(find.text('Dentro.pdf'), findsOneWidget);
  });

  testWidgets('pasta com pai inexistente aparece na raiz', (tester) async {
    await semear(
      tester,
      pastas: [
        {'id': 'p9', 'nome': 'Órfã', 'paiId': 'sumiu'},
      ],
    );
    await abrirBiblioteca(tester);
    expect(find.text('Órfã'), findsOneWidget);
  });

  testWidgets('importar documento já existente avisa e não cria outro item', (
    tester,
  ) async {
    await semear(
      tester,
      recursos: [pdf('r1', 'Resumo.pdf', uri: 'content://docs/a/1')],
    );
    fonte.proximaEscolha = [
      const DocumentoApontado(
        uri: 'content://docs/a/1',
        nome: 'Resumo.pdf',
        tamanho: 100,
      ),
    ];
    await abrirBiblioteca(tester);

    menuAdicionar(tester).onSelected!('pdf');
    await esperar(tester);

    expect(find.textContaining('já está na Biblioteca'), findsOneWidget);
    expect(find.text('Abrir o existente'), findsOneWidget);
    expect(find.text('Cancelar'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await esperar(tester);
    expect(recursosSalvos(), hasLength(1));
    expect(fonte.liberados, isEmpty);
  });

  testWidgets('abrir item apontado usa o apontamento, sem copiar', (
    tester,
  ) async {
    fonte.por('content://docs/a/1', 'Resumo.pdf', [1, 2, 3]);
    await semear(
      tester,
      recursos: [pdf('r1', 'Resumo.pdf', uri: 'content://docs/a/1')],
    );
    await abrirBiblioteca(tester);
    menuDoItem(tester).onSelected!('abrir');
    await esperar(tester);
    expect(fonte.abertos, ['content://docs/a/1']);
  });
}

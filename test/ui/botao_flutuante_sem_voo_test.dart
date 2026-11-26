import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Com o "voo" padrão (Hero), o botão flutuante se solta da tela e se deforma
// no meio da transição. Cada botão deve deslizar junto com a própria tela.
void main() {
  test('nenhum botão flutuante voa entre telas', () {
    final chamada = RegExp(r'FloatingActionButton(\.extended)?\(');
    final problemas = <String>[];
    for (final arquivo in Directory('lib').listSync(recursive: true)) {
      if (arquivo is! File || !arquivo.path.endsWith('.dart')) continue;
      final codigo = arquivo.readAsStringSync();
      final botoes = chamada.allMatches(codigo).length;
      final semVoo = 'heroTag: null'.allMatches(codigo).length;
      if (botoes != semVoo) problemas.add('${arquivo.path}: $botoes/$semVoo');
    }
    expect(problemas, isEmpty);
  });
}

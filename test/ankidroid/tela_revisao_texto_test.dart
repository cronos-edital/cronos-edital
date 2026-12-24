import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/telas/tela_revisao_ankidroid.dart';

void main() {
  test('texto do card do AnkiDroid: sem estilo, blocos viram linhas', () {
    const html =
        '<style>.card{color:red}</style>Assinale:<br><br>A) x<br>B) y'
        '<hr id=answer>B) y<div class=extra>Porque sim.</div>[sound:a.mp3]';
    expect(
      textoDoCardAnki(html),
      'Assinale:\n\nA) x\nB) y\n\nB) y\nPorque sim.',
    );
  });

  test('intervalos sem marcas de isolamento', () {
    expect(limparIntervaloAnki('\u20681\u2069m'), '1m');
    expect(limparIntervaloAnki('\u20685\u2069d'), '5d');
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/widgets/conteudo_flashcard.dart';

String _txt(List<TrechoCard> t) => t
    .map(
      (e) => switch (e) {
        TrechoTexto(:final texto, :final negrito, :final destaque) =>
          destaque ? '[$texto]' : (negrito ? '*$texto*' : texto),
        TrechoImagem(:final nome) => '<img:$nome>',
        TrechoSom(:final nome) => '<som:$nome>',
      },
    )
    .join();

void main() {
  test('texto puro mantém quebras de linha', () {
    expect(_txt(interpretarConteudo('linha 1\nlinha 2')), 'linha 1\nlinha 2');
    expect(interpretarConteudo('  '), isEmpty);
  });

  test(
    'HTML do Anki: negrito, cloze, imagem, som, entidades, estilo removido',
    () {
      final t = interpretarConteudo(
        '<style>.x{}</style><div>A <b>crase</b> &amp; '
        '<span class="cloze">fusão</span></div><img src="m_1.png"><br>'
        'Ouça [sound:m_2.mp3]&nbsp;agora',
      );
      expect(
        _txt(t),
        'A *crase* & [fusão]\n<img:m_1.png>\n\nOuça <som:m_2.mp3> agora',
      );
    },
  );

  test('imagens externas (http) não são carregadas', () {
    expect(
      interpretarConteudo(
        '<img src="https://x/y.png">oi',
      ).whereType<TrechoImagem>(),
      isEmpty,
    );
  });
}

import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../anki/midia_flashcards.dart';

/// Pedaço do conteúdo de um card.
sealed class TrechoCard {
  const TrechoCard();
}

class TrechoTexto extends TrechoCard {
  const TrechoTexto(
    this.texto, {
    this.negrito = false,
    this.italico = false,
    this.sublinhado = false,
    this.destaque = false,
  });
  final String texto;
  final bool negrito;
  final bool italico;
  final bool sublinhado;

  /// Resposta de cloze.
  final bool destaque;
}

class TrechoImagem extends TrechoCard {
  const TrechoImagem(this.nome);
  final String nome;
}

class TrechoSom extends TrechoCard {
  const TrechoSom(this.nome);
  final String nome;
}

String _entidades(String s) => s
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&apos;', "'")
    .replaceAllMapped(
      RegExp(r'&#(\d+);'),
      (m) => String.fromCharCode(int.parse(m[1]!)),
    )
    .replaceAllMapped(
      RegExp(r'&#x([0-9a-fA-F]+);'),
      (m) => String.fromCharCode(int.parse(m[1]!, radix: 16)),
    )
    .replaceAll('&amp;', '&');

final _token = RegExp(
  r'''<style[\s\S]*?</style>|<script[\s\S]*?</script>|\[sound:([^\]]+)\]|<(/?)([a-zA-Z][a-zA-Z0-9]*)([^>]*)>''',
  caseSensitive: false,
);
final _src = RegExp(
  r'''\ssrc\s*=\s*(?:"([^"]+)"|'([^']+)'|([^\s>]+))''',
  caseSensitive: false,
);

/// HTML simples (o que os cards do Anki e do app usam) → trechos.
/// Suporta quebras (`br`, `div`, `p`, `li`, `hr`), negrito, itálico,
/// sublinhado, `span.cloze`, imagens e `[sound:]`. O resto vira texto.
List<TrechoCard> interpretarConteudo(String? html) {
  final s = html ?? '';
  // Texto puro (cards criados no app): mantém as quebras de linha.
  if (!RegExp(r'<[a-zA-Z/!][^>]*>').hasMatch(s) && !s.contains('[sound:')) {
    final t = s.trim();
    return t.isEmpty ? const [] : [TrechoTexto(t)];
  }
  final out = <TrechoCard>[];
  var negrito = 0, italico = 0, sublinhado = 0, destaque = 0;
  final pilhaSpan = <bool>[];
  void texto(String t) {
    if (t.isEmpty) return;
    out.add(
      TrechoTexto(
        _entidades(t),
        negrito: negrito > 0,
        italico: italico > 0,
        sublinhado: sublinhado > 0,
        destaque: destaque > 0,
      ),
    );
  }

  void quebra() {
    if (out.isEmpty) return;
    final u = out.last;
    if (u is TrechoTexto && u.texto.endsWith('\n')) return;
    out.add(const TrechoTexto('\n'));
  }

  var pos = 0;
  for (final m in _token.allMatches(s)) {
    texto(s.substring(pos, m.start).replaceAll(RegExp(r'[\r\n\t]+'), ' '));
    pos = m.end;
    if (m[1] != null) {
      out.add(TrechoSom(m[1]!.trim()));
      continue;
    }
    final tag = m[3]?.toLowerCase();
    if (tag == null) continue; // style/script
    final fecha = m[2] == '/';
    switch (tag) {
      case 'br':
        out.add(const TrechoTexto('\n'));
      case 'div' ||
          'p' ||
          'li' ||
          'tr' ||
          'h1' ||
          'h2' ||
          'h3' ||
          'h4' ||
          'ul' ||
          'ol' ||
          'table':
        quebra();
      case 'hr':
        quebra();
        out.add(const TrechoTexto('\n'));
      case 'b' || 'strong':
        negrito += fecha ? -1 : 1;
      case 'i' || 'em':
        italico += fecha ? -1 : 1;
      case 'u':
        sublinhado += fecha ? -1 : 1;
      case 'span':
        if (fecha) {
          if (pilhaSpan.isNotEmpty && pilhaSpan.removeLast()) destaque--;
        } else {
          final ehCloze = RegExp(
            r'class\s*=\s*"?[^">]*\bcloze\b',
            caseSensitive: false,
          ).hasMatch(m[4] ?? '');
          pilhaSpan.add(ehCloze);
          if (ehCloze) destaque++;
        }
      case 'img':
        final ms = _src.firstMatch(m[4] ?? '');
        final nome = ms == null ? null : (ms[1] ?? ms[2] ?? ms[3]);
        if (nome != null && !nome.startsWith('http')) {
          quebra();
          out.add(TrechoImagem(Uri.decodeFull(nome)));
          out.add(const TrechoTexto('\n'));
        }
    }
    negrito = negrito.clamp(0, 99);
    italico = italico.clamp(0, 99);
    sublinhado = sublinhado.clamp(0, 99);
    destaque = destaque.clamp(0, 99);
  }
  texto(s.substring(pos).replaceAll(RegExp(r'[\r\n\t]+'), ' '));
  // tira quebras nas pontas
  while (out.isNotEmpty &&
      out.first is TrechoTexto &&
      (out.first as TrechoTexto).texto.trim().isEmpty) {
    out.removeAt(0);
  }
  while (out.isNotEmpty &&
      out.last is TrechoTexto &&
      (out.last as TrechoTexto).texto.trim().isEmpty) {
    out.removeLast();
  }
  return out;
}

/// Mostra o conteúdo de um card com formatação, imagens e áudio.
class ConteudoFlashcard extends StatelessWidget {
  const ConteudoFlashcard(
    this.html, {
    super.key,
    this.estilo,
    this.alinhamento = TextAlign.center,
    this.vazio = '(sem conteúdo)',
  });

  final String? html;
  final TextStyle? estilo;
  final TextAlign alinhamento;
  final String vazio;

  @override
  Widget build(BuildContext context) {
    final trechos = interpretarConteudo(html);
    final base = estilo ?? DefaultTextStyle.of(context).style;
    if (trechos.isEmpty) {
      return Text(vazio, textAlign: alinhamento, style: base);
    }
    final filhos = <Widget>[];
    var spans = <InlineSpan>[];
    void fecharTexto() {
      if (spans.isEmpty) return;
      filhos.add(
        Text.rich(
          TextSpan(children: spans),
          textAlign: alinhamento,
          style: base,
        ),
      );
      spans = [];
    }

    for (final t in trechos) {
      switch (t) {
        case TrechoTexto():
          spans.add(
            TextSpan(
              text: t.texto,
              style: TextStyle(
                fontWeight: t.negrito || t.destaque ? FontWeight.bold : null,
                fontStyle: t.italico ? FontStyle.italic : null,
                decoration: t.sublinhado ? TextDecoration.underline : null,
                color: t.destaque ? const Color(0xFF64B5F6) : null,
              ),
            ),
          );
        case TrechoSom():
          spans.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: _BotaoSom(t.nome),
            ),
          );
        case TrechoImagem():
          fecharTexto();
          filhos.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: _ImagemMidia(t.nome),
            ),
          );
      }
    }
    fecharTexto();
    final alinh = switch (alinhamento) {
      TextAlign.left || TextAlign.start => CrossAxisAlignment.start,
      TextAlign.right || TextAlign.end => CrossAxisAlignment.end,
      _ => CrossAxisAlignment.center,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: alinh,
      children: filhos,
    );
  }
}

class _ImagemMidia extends StatelessWidget {
  const _ImagemMidia(this.nome);
  final String nome;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: MidiaFlashcards.instancia().then((m) => m.ler(nome)),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const SizedBox(
            height: 48,
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        final b = snap.data;
        if (b == null) {
          return const Text(
            '[imagem não encontrada]',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          );
        }
        return ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: Image.memory(
            b,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => const Text(
              '[imagem em formato não suportado]',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ),
        );
      },
    );
  }
}

class _BotaoSom extends StatefulWidget {
  const _BotaoSom(this.nome);
  final String nome;

  @override
  State<_BotaoSom> createState() => _BotaoSomState();
}

class _BotaoSomState extends State<_BotaoSom> {
  AudioPlayer? _player;
  bool _tocando = false;
  bool _erro = false;

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  String get _mime {
    final n = widget.nome.toLowerCase();
    if (n.endsWith('.mp3')) return 'audio/mpeg';
    if (n.endsWith('.ogg') || n.endsWith('.oga')) return 'audio/ogg';
    if (n.endsWith('.wav')) return 'audio/wav';
    if (n.endsWith('.m4a') || n.endsWith('.aac')) return 'audio/mp4';
    if (n.endsWith('.opus')) return 'audio/opus';
    return 'audio/mpeg';
  }

  Future<void> _tocar() async {
    try {
      final b = await (await MidiaFlashcards.instancia()).ler(widget.nome);
      if (b == null) {
        setState(() => _erro = true);
        return;
      }
      final p = _player ??= AudioPlayer()
        ..onPlayerComplete.listen((_) {
          if (mounted) setState(() => _tocando = false);
        });
      await p.stop();
      setState(() => _tocando = true);
      await p.play(BytesSource(b, mimeType: _mime));
    } catch (e) {
      if (mounted) {
        setState(() {
          _tocando = false;
          _erro = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Semantics(
        button: true,
        label: 'Tocar áudio',
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: _tocar,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(
              _erro
                  ? Icons.volume_off
                  : (_tocando ? Icons.volume_up : Icons.play_circle_outline),
              size: 28,
              color: _erro ? Colors.grey : const Color(0xFF64B5F6),
            ),
          ),
        ),
      ),
    );
  }
}

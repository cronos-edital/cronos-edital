/// Renderizador dos templates de card do Anki (subconjunto usado na prática):
/// `{{Campo}}`, `{{FrontSide}}`, `{{#Campo}}…{{/Campo}}`, `{{^Campo}}…{{/Campo}}`,
/// filtros `cloze:`, `text:`, `hint:`, `type:`, `furigana:`, `kana:`, `kanji:`
/// e os especiais `Tags`, `Deck`, `Subdeck`, `Card`, `Type`.
library;

class ContextoTemplate {
  const ContextoTemplate({
    required this.campos,
    this.tags = const [],
    this.baralho = const [],
    this.nomeCard = '',
    this.nomeTipo = '',
    this.clozeAlvo,
  });

  final Map<String, String> campos;
  final List<String> tags;
  final List<String> baralho;
  final String nomeCard;
  final String nomeTipo;

  /// Número do cloze deste card (ord + 1) em tipos de nota cloze.
  final int? clozeAlvo;
}

/// Resultado de renderizar um card: frente e só a parte da resposta.
class CardRenderizado {
  const CardRenderizado(this.frente, this.verso);
  final String frente;
  final String verso;
}

final _tag = RegExp(r'\{\{\s*([#^/]?)([^}]*?)\s*\}\}');

String _semHtml(String s) => s
    .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), ' ')
    .replaceAll(RegExp(r'<[^>]*>'), '')
    .replaceAll('&nbsp;', ' ');

bool _vazio(String s) =>
    _semHtml(s).replaceAll(RegExp(r'\s+'), '').isEmpty &&
    !RegExp(r'<img|\[sound:', caseSensitive: false).hasMatch(s);

/// Clozes presentes num texto (números distintos, ordenados).
Set<int> numerosCloze(String texto) => {
  for (final m in RegExp(r'\{\{c(\d+)::').allMatches(texto)) int.parse(m[1]!),
};

final _cloze = RegExp(r'\{\{c(\d+)::([\s\S]*?)(?:::([\s\S]*?))?\}\}');

String _renderCloze(String texto, int? alvo, {required bool frente}) {
  // Clozes aninhados são raros; resolvemos de dentro para fora.
  var atual = texto;
  for (var i = 0; i < 5 && _cloze.hasMatch(atual); i++) {
    atual = atual.replaceAllMapped(_cloze, (m) {
      final n = int.parse(m[1]!);
      final resposta = m[2] ?? '';
      final dica = m[3];
      if (n != alvo) return resposta;
      if (frente) {
        return '<span class="cloze">[${dica == null || dica.isEmpty ? '...' : dica}]</span>';
      }
      return '<span class="cloze">$resposta</span>';
    });
  }
  return atual;
}

String _aplicarFiltros(
  String valor,
  List<String> filtros,
  ContextoTemplate ctx, {
  required bool frente,
}) {
  var v = valor;
  for (final f in filtros.reversed) {
    switch (f.trim()) {
      case 'cloze':
        if (ctx.clozeAlvo != null && !numerosCloze(v).contains(ctx.clozeAlvo)) {
          return '';
        }
        v = _renderCloze(v, ctx.clozeAlvo, frente: frente);
      case 'text':
        v = _semHtml(v);
      case 'type':
      case 'cloze-only':
        return '';
      case 'furigana':
      case 'kanji':
        v = v.replaceAllMapped(RegExp(r' ?([^ >]+?)\[(.+?)\]'), (m) => m[1]!);
      case 'kana':
        v = v.replaceAllMapped(RegExp(r' ?([^ >]+?)\[(.+?)\]'), (m) => m[2]!);
      case 'hint':
      case '':
        break;
      default:
        // filtros de add-ons/tts: mostramos o valor sem transformação
        if (f.startsWith('tts')) return '';
    }
  }
  return v;
}

String _valorCampo(String nome, ContextoTemplate ctx, String frontSide) {
  switch (nome) {
    case 'FrontSide':
      return frontSide;
    case 'Tags':
      return ctx.tags.join(' ');
    case 'Deck':
      return ctx.baralho.join('::');
    case 'Subdeck':
      return ctx.baralho.isEmpty ? '' : ctx.baralho.last;
    case 'Card':
      return ctx.nomeCard;
    case 'Type':
      return ctx.nomeTipo;
  }
  return ctx.campos[nome] ?? '';
}

/// Renderiza um template. Seções `{{#X}}` exigem X não vazio; `{{^X}}`, vazio.
String renderizarTemplate(
  String template,
  ContextoTemplate ctx, {
  required bool frente,
  String frontSide = '',
}) {
  final out = StringBuffer();
  // pilha de seções: (nome, mostrar?)
  final pilha = <(String, bool)>[];
  bool visivel() => pilha.every((s) => s.$2);
  var pos = 0;
  for (final m in _tag.allMatches(template)) {
    if (visivel()) out.write(template.substring(pos, m.start));
    pos = m.end;
    final tipo = m[1]!;
    final corpo = m[2]!.trim();
    if (tipo == '#' || tipo == '^') {
      final partes = corpo.split(':');
      final nome = partes.last.trim();
      var valor = _valorCampo(nome, ctx, frontSide);
      if (partes.length > 1) {
        valor = _aplicarFiltros(
          valor,
          partes.sublist(0, partes.length - 1),
          ctx,
          frente: frente,
        );
      }
      final cheio = !_vazio(valor);
      pilha.add((nome, tipo == '#' ? cheio : !cheio));
    } else if (tipo == '/') {
      final nome = corpo.split(':').last.trim();
      final i = pilha.lastIndexWhere((s) => s.$1 == nome);
      if (i >= 0) pilha.removeRange(i, pilha.length);
    } else if (visivel()) {
      final partes = corpo.split(':');
      final nome = partes.last.trim();
      var valor = _valorCampo(nome, ctx, frontSide);
      if (partes.length > 1) {
        valor = _aplicarFiltros(
          valor,
          partes.sublist(0, partes.length - 1),
          ctx,
          frente: frente,
        );
      }
      out.write(valor);
    }
  }
  if (visivel()) out.write(template.substring(pos));
  return out.toString();
}

/// Renderiza frente e verso de um card. O verso devolvido é só a resposta:
/// o que vem depois de `<hr id=answer>` ou, sem ele, o template sem a frente.
CardRenderizado renderizarCard({
  required String templateFrente,
  required String templateVerso,
  required ContextoTemplate ctx,
}) {
  final frente = renderizarTemplate(templateFrente, ctx, frente: true).trim();
  const marca = '\u0000FRENTE\u0000';
  var verso = renderizarTemplate(
    templateVerso,
    ctx,
    frente: false,
    frontSide: marca,
  );
  final hr = RegExp(r'<hr[^>]*id\s*=\s*"?answer"?[^>]*>', caseSensitive: false);
  final mHr = hr.firstMatch(verso);
  if (mHr != null) {
    verso = verso.substring(mHr.end);
  } else {
    verso = verso.replaceAll(marca, '');
  }
  verso = verso.replaceAll(marca, '').trim();
  return CardRenderizado(frente, verso);
}

/// A frente está vazia (o Anki não gera esse card).
bool frenteVazia(String html) => _vazio(html);

import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Extensões aceitas para o arquivo do edital, alinhadas ao proxy público.
const Set<String> kExtensoesEdital = {'.json', '.pdf'};

/// Extensões aceitas para a imagem de capa.
const Set<String> kExtensoesCapa = {'.png', '.jpg', '.jpeg'};

/// Um edital cadastrado pelo administrador.
///
/// O painel não hospeda os arquivos: ele registra onde cada edital está na
/// origem oficial de distribuição e o proxy existente busca o conteúdo por
/// lá. O `id` é derivado do título e da pasta, então o mesmo edital não vira
/// duplicata quando é cadastrado de novo.
class EditalRegistro {
  const EditalRegistro({
    required this.id,
    required this.titulo,
    required this.orgao,
    required this.banca,
    required this.cargo,
    required this.ano,
    required this.descricao,
    required this.pasta,
    required this.arquivoRelativo,
    required this.imagemRelativa,
    required this.premium,
    required this.criadoEm,
    this.salario = '',
    this.materias = '',
  });

  final String id;
  final String titulo;
  final String orgao;
  final String banca;
  final String cargo;
  final String ano;
  final String descricao;
  final String salario;

  /// Lista livre (um por linha, ou separada por vírgula) de matérias/
  /// conteúdo programático. Hoje só é preenchido manualmente pelo admin --
  /// o buscador não extrai isso das fontes que varre.
  final String materias;

  /// Pasta do edital na origem oficial, sem barras nas pontas.
  final String pasta;

  /// Caminho do arquivo do edital, relativo à origem oficial.
  final String arquivoRelativo;

  /// Caminho da capa, relativo à origem oficial. Vazio quando não há capa.
  final String imagemRelativa;

  final bool premium;
  final DateTime? criadoEm;

  /// Linhas lidas do banco ou recebidas pela API.
  ///
  /// Por padrão o `id` é derivado de título+pasta (cadastro novo). Ao
  /// **editar** um edital já existente, passe `idExistente` para preservar
  /// o id original mesmo que o título mude -- sem isso, mudar o título de
  /// um edital aprovado criaria um registro duplicado em vez de atualizar
  /// o existente.
  factory EditalRegistro.fromMapa(
    Map<String, Object?> linha, {
    String? idExistente,
  }) {
    final titulo = _texto(linha, 'titulo', max: 200);
    if (titulo.isEmpty) {
      throw ArgumentError('O título do edital é obrigatório.');
    }
    final arquivo = _caminhoSeguro(linha, 'arquivo');
    final imagem = _caminhoSeguro(linha, 'imagem', extensoes: kExtensoesCapa);
    if (arquivo.isNotEmpty) {
      _exigirExtensao(arquivo, kExtensoesEdital, 'arquivo');
    }
    final pasta = _pastaDoEdital(
      _caminhoSeguro(linha, 'pasta'),
      arquivo,
      titulo,
    );
    // O ano é normalizado logo abaixo, então um texto livre longo aqui é
    // descartado como inválido, e não recusado por tamanho.
    final ano = (linha['ano'] ?? '').toString().trim();
    return EditalRegistro(
      id: (idExistente != null && idExistente.trim().isNotEmpty)
          ? idExistente.trim()
          : idDeEdital(titulo, pasta),
      titulo: titulo,
      orgao: _texto(linha, 'orgao', max: 160),
      banca: _texto(linha, 'banca', max: 120),
      cargo: _texto(linha, 'cargo', max: 160),
      ano: _anoValido(ano),
      descricao: _texto(linha, 'descricao', max: 500),
      pasta: pasta,
      arquivoRelativo: arquivo,
      imagemRelativa: imagem,
      premium: _booleano(linha, 'premium'),
      criadoEm: _data(linha['criado_em']),
      salario: _texto(linha, 'salario', max: 160),
      materias: _texto(linha, 'materias', max: 4000),
    );
  }

  /// Identificador estável: mesmo título e pasta geram o mesmo id.
  static String idDeEdital(String titulo, String pasta) {
    final base = '$titulo|$pasta'.toLowerCase();
    final digito = sha256.convert(utf8.encode(base)).toString();
    final prefixo = _slug(titulo);
    return prefixo.isEmpty
        ? digito.substring(0, 12)
        : '$prefixo-${digito.substring(0, 6)}';
  }

  Map<String, Object?> paraMapa() => {
    'id': id,
    'titulo': titulo,
    'orgao': orgao,
    'banca': banca,
    'cargo': cargo,
    'ano': ano,
    'descricao': descricao,
    'pasta': pasta,
    'arquivo': arquivoRelativo,
    'imagem': imagemRelativa,
    'premium': premium ? 'true' : 'false',
    'salario': salario,
    'materias': materias,
    if (criadoEm != null) 'criado_em': criadoEm!.toUtc().toIso8601String(),
  };

  /// Resumo no formato que o aplicativo e o painel já consomem.
  Map<String, Object?> paraResumo() => {
    'id': id,
    'titulo': titulo,
    'orgao': orgao,
    'banca': banca,
    'cargo': cargo,
    'ano': ano,
    'imagem': imagemRelativa.isEmpty ? '' : '/$imagemRelativa',
    'salario': salario,
    'materias': materias,
  };

  /// Registro completo para a API. `premium` é booleano, como o cliente
  /// espera; a versão em texto serve para colunas e comparação textual.
  Map<String, Object?> paraJson() => {...paraMapa(), 'premium': premium};

  static String _texto(
    Map<String, Object?> linha,
    String chave, {
    int max = 200,
  }) {
    final valor = (linha[chave] ?? '').toString().trim();
    if (valor.length > max) {
      throw ArgumentError('O campo $chave excede $max caracteres.');
    }
    return valor;
  }

  /// Caminho relativo à origem oficial, sem travessia e sem URL absoluta.
  static String _caminhoSeguro(
    Map<String, Object?> linha,
    String chave, {
    bool pastaObrigatoria = false,
    Set<String> extensoes = const {},
  }) {
    final bruto = (linha[chave] ?? '').toString().trim();
    if (bruto.isEmpty) {
      if (pastaObrigatoria) {
        throw ArgumentError('A pasta do edital é obrigatória.');
      }
      return '';
    }
    final valor = _decodificarPercent(bruto);
    final uri = Uri.tryParse(valor);
    if (uri != null && uri.scheme.isNotEmpty) {
      throw ArgumentError('O caminho $chave deve ser relativo à origem.');
    }
    if (valor.startsWith('/')) {
      throw ArgumentError('O caminho $chave não pode começar com barra.');
    }
    final segmentos = valor
        .split('/')
        .map((segmento) => segmento.trim())
        .toList();
    if (segmentos.any(
      (segmento) => segmento.isEmpty || segmento == '.' || segmento == '..',
    )) {
      throw ArgumentError('O caminho $chave é inválido.');
    }
    final caminho = segmentos.join('/');
    if (extensoes.isNotEmpty) {
      _exigirExtensao(caminho, extensoes, chave);
    }
    return caminho;
  }

  static void _exigirExtensao(
    String caminho,
    Set<String> permitidas,
    String chave,
  ) {
    final partes = caminho.split('/');
    final extensao = '.${partes.last.split('.').last.toLowerCase()}';
    if (!permitidas.contains(extensao)) {
      throw ArgumentError('Extensão não permitida em $chave.');
    }
  }

  /// Aceita apenas ano de quatro dígitos; texto livre vira o ano atual.
  static String _anoValido(String ano) {
    if (RegExp(r'^(19|20)\d{2}$').hasMatch(ano)) return ano;
    return DateTime.now().toUtc().year.toString();
  }

  static bool _booleano(Map<String, Object?> linha, String chave) {
    final bruto = (linha[chave] ?? '').toString().trim().toLowerCase();
    if (bruto.isEmpty) return false;
    if (bruto == 'true' || bruto == 't' || bruto == '1') return true;
    if (bruto == 'false' || bruto == 'f' || bruto == '0') return false;
    throw ArgumentError('O campo $chave deve ser verdadeiro ou falso.');
  }

  static DateTime? _data(Object? valor) {
    if (valor is DateTime) return valor.toUtc();
    final texto = (valor ?? '').toString().trim();
    if (texto.isEmpty) return null;
    return DateTime.tryParse(texto)?.toUtc();
  }

  /// Decodifica `%XX` sem falhar em acento literal, como no catálogo.
  static String _decodificarPercent(String valor) {
    if (!valor.contains('%')) return valor;
    final bytes = <int>[];
    for (var indice = 0; indice < valor.length; indice++) {
      final caractere = valor[indice];
      if (caractere == '%' && indice + 2 < valor.length) {
        final hexadecimal = valor.substring(indice + 1, indice + 3);
        final byte = int.tryParse(hexadecimal, radix: 16);
        if (byte != null) {
          bytes.add(byte);
          indice += 2;
          continue;
        }
      }
      bytes.addAll(utf8.encode(caractere));
    }
    return utf8.decode(bytes);
  }

  /// A pasta vem do próprio cadastro; na falta, sai do caminho do arquivo e,
  /// sem arquivo, do título. Registrar o edital nunca exige digitar a pasta.
  static String _pastaDoEdital(
    String informado,
    String arquivo,
    String titulo,
  ) {
    if (informado.isNotEmpty) return informado;
    if (arquivo.contains('/')) {
      return arquivo.substring(0, arquivo.lastIndexOf('/'));
    }
    final derivada = _slug(titulo);
    if (derivada.isEmpty) {
      throw ArgumentError('Informe a pasta do edital.');
    }
    return derivada;
  }

  /// `Analista de Sistemas - TJPI` vira `analista-de-sistemas-tjpi`.
  static String _slug(String texto) {
    final normalizado = texto
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return normalizado.length <= 40
        ? normalizado
        : normalizado.substring(0, 40);
  }
}

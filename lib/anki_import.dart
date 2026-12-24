import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'log_utils.dart';

/// Limites de segurança aplicados antes e durante a leitura de um .apkg.
class LimitesApkg {
  static const tamanhoMaximoArquivo = 100 * 1024 * 1024;
  static const tamanhoMaximoDescompactado = 300 * 1024 * 1024;
  static const tamanhoMaximoEntrada = 200 * 1024 * 1024;
  static const quantidadeMaximaEntradas = 1000;
  static const quantidadeMaximaNotas = 100000;
  static const tamanhoMaximoCampos = 1024 * 1024;
  static const quantidadeMaximaCampos = 100;
}

/// Resultado da leitura de um .apkg: um mapa nome-do-baralho -> lista de
/// {front, back}, no mesmo formato usado pelos outros importadores
/// (JSON/CSV) em tela_flashcards.dart.
class ResultadoApkg {
  final Map<String, List<Map<String, String>>> porBaralho;
  final String? aviso;

  /// Histórico de revisões do Anki por card (chave = `ankiCid` gravado em
  /// cada card de [porBaralho]). Vazio quando o pacote não traz `revlog`
  /// (por exemplo, exportado sem agendamento).
  final Map<String, List<RevisaoAnki>> revlog;
  ResultadoApkg(this.porBaralho, {this.aviso, this.revlog = const {}});

  int get totalRevisoes => revlog.values.fold(0, (a, l) => a + l.length);
}

/// Uma linha da tabela `revlog` do Anki já validada.
class RevisaoAnki {
  const RevisaoAnki({required this.quando, required this.rating});

  final DateTime quando;

  /// Nota 1–4 (Again/Hard/Good/Easy).
  final int rating;
}

/// Converte linhas `revlog` (id em ms, ease, type) em [RevisaoAnki],
/// descartando reagendamentos manuais (type 4 / ease 0) e valores fora da
/// faixa. Exposto para testes.
List<RevisaoAnki> converterRevlogAnki(Iterable<Map<String, Object?>> linhas) {
  final saida = <RevisaoAnki>[];
  for (final l in linhas) {
    final id = l['id'];
    final ease = l['ease'];
    final type = l['type'];
    if (id is! int || ease is! int) continue;
    if (type == 4 || ease < 1 || ease > 4) continue;
    if (id <= 0) continue;
    saida.add(
      RevisaoAnki(
        quando: DateTime.fromMillisecondsSinceEpoch(id, isUtc: true),
        rating: ease,
      ),
    );
  }
  saida.sort((a, b) => a.quando.compareTo(b.quando));
  return saida;
}

class _LimitesRevlog {
  static const quantidadeMaxima = 500000;
}

/// Remove tags Anki de áudio/imagem ([sound:...], <img ...>) e HTML,
/// deixando só o texto — o app não tem player de áudio embutido, então
/// esses trechos são apenas descartados (o texto continua importável).
String _limparCampoAnki(String campo) {
  var texto = campo.replaceAll(RegExp(r'\[sound:[^\]]*\]'), '');
  texto = texto.replaceAll(
    RegExp(r'<img[^>]*>', caseSensitive: false),
    '[imagem]',
  );
  texto = texto
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</div>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]*>'), '');
  texto = texto
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'");
  return texto.trim();
}

/// Lê um arquivo .apkg (bytes brutos) e devolve os cards agrupados por
/// baralho. Faz uma simplificação consciente: o Anki permite reorganizar
/// campos por "note type" (modelo); aqui assumimos que os dois primeiros
/// campos de cada nota são frente/verso — válido para os modelos mais
/// comuns (Basic, Basic (and reversed), Cloze simples).
Future<ResultadoApkg> lerApkg(
  Uint8List bytes, {
  required String nomeArquivo,
}) async {
  if (bytes.length > LimitesApkg.tamanhoMaximoArquivo) {
    throw const FormatException('O arquivo .apkg excede o limite de 100 MB.');
  }

  Archive archive;
  try {
    var quantidadeEntradas = 0;
    var tamanhoDescompactado = 0;
    archive = ZipDecoder().decodeBytes(
      bytes,
      callback: (entry) {
        quantidadeEntradas++;
        if (quantidadeEntradas > LimitesApkg.quantidadeMaximaEntradas) {
          throw const FormatException('O .apkg contém entradas demais.');
        }
        final nome = entry.name.replaceAll('\\', '/');
        if (nome.startsWith('/') || nome.split('/').contains('..')) {
          throw const FormatException(
            'O .apkg contém um caminho interno inválido.',
          );
        }
        if (entry.size < 0 || entry.size > LimitesApkg.tamanhoMaximoEntrada) {
          throw const FormatException(
            'Uma entrada do .apkg excede o limite permitido.',
          );
        }
        tamanhoDescompactado += entry.size;
        if (tamanhoDescompactado > LimitesApkg.tamanhoMaximoDescompactado) {
          throw const FormatException(
            'O conteúdo descompactado do .apkg excede o limite permitido.',
          );
        }
      },
    );
  } catch (e) {
    if (e is FormatException) rethrow;
    // Converte o erro baixo-nível do decoder de zip numa mensagem que o
    // usuário entende; loga o original (ex: corrupção específica do
    // arquivo) porque a FormatException lançada abaixo não carrega detalhe.
    logErroTratado('lerApkg[decodeBytes]', e);
    throw const FormatException(
      'Esse arquivo não é um .zip/.apkg válido — confirme se escolheu o arquivo certo.',
    );
  }

  ArchiveFile? dbFile;
  for (final nome in ['collection.anki21', 'collection.anki2']) {
    final encontrado = archive.files
        .where((f) => f.name == nome && f.isFile)
        .toList();
    if (encontrado.isNotEmpty) {
      dbFile = encontrado.first;
      break;
    }
  }

  if (dbFile == null) {
    // Anki 2.1.50+ passou a exportar o banco comprimido (zstd) como
    // "collection.anki21b" por padrão — formato que este leitor não
    // decodifica (exigiria uma biblioteca de zstd que não está disponível
    // aqui). Detectamos esse caso pra dar uma instrução clara em vez de
    // um erro genérico.
    final temFormatoNovo = archive.files.any(
      (f) => f.name == 'collection.anki21b' && f.isFile,
    );
    if (temFormatoNovo) {
      throw const FormatException(
        'Este .apkg foi exportado no formato novo e compactado do Anki (2.1.50+), que este app ainda não lê.\n\n'
        'No Anki, exporte de novo marcando a opção "Support older Anki versions" '
        '(nas versões em português: "Ter suporte a versões mais antigas do Anki") '
        'na tela de exportação — isso gera um .apkg no formato antigo, que este app já entende.',
      );
    }
    throw const FormatException(
      'Arquivo .apkg inválido: não encontrei o banco de dados do Anki dentro do pacote.',
    );
  }

  if (dbFile.size > LimitesApkg.tamanhoMaximoEntrada) {
    throw const FormatException(
      'O banco de dados do .apkg excede o limite permitido.',
    );
  }
  final bytesDoBanco = dbFile.readBytes();
  if (bytesDoBanco == null ||
      bytesDoBanco.length > LimitesApkg.tamanhoMaximoEntrada) {
    throw const FormatException(
      'Não foi possível ler o banco de dados do .apkg com segurança.',
    );
  }

  // sqflite precisa de um caminho de arquivo real — grava num arquivo
  // temporário, lê, depois apaga.
  final tempDir = await getTemporaryDirectory();
  final tempPath =
      '${tempDir.path}/anki_import_${DateTime.now().microsecondsSinceEpoch}.sqlite';
  final tempFile = File(tempPath);
  await tempFile.writeAsBytes(bytesDoBanco);

  final porBaralho = <String, List<Map<String, String>>>{};
  final revlog = <String, List<RevisaoAnki>>{};
  String? aviso;

  try {
    final db = await openDatabase(tempPath, readOnly: true);
    try {
      // notes.flds = campos da nota, separados pelo caractere 0x1f.
      final tabela = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'notes'",
      );
      if (tabela.isEmpty) {
        throw const FormatException(
          'O banco do .apkg não contém a tabela de notas esperada.',
        );
      }
      final contagem =
          Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM notes'),
          ) ??
          0;
      if (contagem > LimitesApkg.quantidadeMaximaNotas) {
        throw const FormatException('O .apkg contém notas demais.');
      }
      final temCards = (await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'cards'",
      )).isNotEmpty;
      // Primeiro card (ord mínimo) de cada nota: é ele que recebe o
      // histórico de revisões importado.
      final notas = temCards
          ? await db.rawQuery(
              'SELECT n.flds AS flds, '
              '(SELECT c.id FROM cards c WHERE c.nid = n.id '
              'ORDER BY c.ord LIMIT 1) AS cid '
              'FROM notes n LIMIT ${LimitesApkg.quantidadeMaximaNotas}',
            )
          : await db.rawQuery(
              'SELECT flds FROM notes LIMIT ${LimitesApkg.quantidadeMaximaNotas}',
            );
      final temRevlog =
          temCards &&
          (await db.rawQuery(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'revlog'",
          )).isNotEmpty;
      if (temRevlog) {
        final linhas = await db.rawQuery(
          'SELECT cid, id, ease, type FROM revlog ORDER BY id '
          'LIMIT ${_LimitesRevlog.quantidadeMaxima}',
        );
        final porCid = <String, List<Map<String, Object?>>>{};
        for (final l in linhas) {
          final cid = l['cid'];
          if (cid is! int) continue;
          porCid.putIfAbsent(cid.toString(), () => []).add(l);
        }
        for (final e in porCid.entries) {
          final convertidas = converterRevlogAnki(e.value);
          if (convertidas.isNotEmpty) revlog[e.key] = convertidas;
        }
      }
      final nomeBaralho = nomeArquivo.replaceAll(
        RegExp(r'\.(apkg|zip)$', caseSensitive: false),
        '',
      );

      for (final nota in notas) {
        final flds = (nota['flds'] as String?) ?? '';
        if (flds.length > LimitesApkg.tamanhoMaximoCampos) {
          throw const FormatException(
            'Uma nota do .apkg contém campos grandes demais.',
          );
        }
        final campos = flds.split('\u001f');
        if (campos.length > LimitesApkg.quantidadeMaximaCampos) {
          throw const FormatException(
            'Uma nota do .apkg contém campos demais.',
          );
        }
        if (campos.isEmpty) continue;
        final frente = _limparCampoAnki(campos[0]);
        final verso = campos.length > 1 ? _limparCampoAnki(campos[1]) : '';
        if (frente.isEmpty) continue;
        final cid = nota['cid'];
        porBaralho.putIfAbsent(nomeBaralho, () => []).add({
          'front': frente,
          'back': verso,
          if (cid is int) 'ankiCid': cid.toString(),
        });
      }

      if (porBaralho.isEmpty) {
        aviso =
            'Nenhum card com conteúdo reconhecível foi encontrado neste .apkg.';
      }
    } finally {
      await db.close();
    }
  } finally {
    if (await tempFile.exists()) {
      await tempFile.delete();
    }
  }

  // Mantém só o histórico de cards efetivamente importados.
  final cidsImportados = {
    for (final l in porBaralho.values)
      for (final c in l)
        if (c['ankiCid'] != null) c['ankiCid']!,
  };
  revlog.removeWhere((cid, _) => !cidsImportados.contains(cid));
  return ResultadoApkg(porBaralho, aviso: aviso, revlog: revlog);
}

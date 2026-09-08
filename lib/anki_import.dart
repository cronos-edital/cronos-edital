import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'log_utils.dart';

/// Resultado da leitura de um .apkg: um mapa nome-do-baralho -> lista de
/// {front, back}, no mesmo formato usado pelos outros importadores
/// (JSON/CSV) em tela_flashcards.dart.
class ResultadoApkg {
  final Map<String, List<Map<String, String>>> porBaralho;
  final String? aviso;
  ResultadoApkg(this.porBaralho, {this.aviso});
}

/// Remove tags Anki de áudio/imagem ([sound:...], <img ...>) e HTML,
/// deixando só o texto — o app não tem player de áudio embutido, então
/// esses trechos são apenas descartados (o texto continua importável).
String _limparCampoAnki(String campo) {
  var texto = campo.replaceAll(RegExp(r'\[sound:[^\]]*\]'), '');
  texto = texto.replaceAll(RegExp(r'<img[^>]*>', caseSensitive: false), '[imagem]');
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
Future<ResultadoApkg> lerApkg(Uint8List bytes, {required String nomeArquivo}) async {
  Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (e) {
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
    final encontrado = archive.files.where((f) => f.name == nome && f.isFile).toList();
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
    final temFormatoNovo = archive.files.any((f) => f.name == 'collection.anki21b' && f.isFile);
    if (temFormatoNovo) {
      throw const FormatException(
        'Este .apkg foi exportado no formato novo e compactado do Anki (2.1.50+), que este app ainda não lê.\n\n'
        'No Anki, exporte de novo marcando a opção "Support older Anki versions" '
        '(nas versões em português: "Ter suporte a versões mais antigas do Anki") '
        'na tela de exportação — isso gera um .apkg no formato antigo, que este app já entende.',
      );
    }
    throw const FormatException('Arquivo .apkg inválido: não encontrei o banco de dados do Anki dentro do pacote.');
  }

  final List<int> bytesDoBanco = dbFile.content as List<int>;

  // sqflite precisa de um caminho de arquivo real — grava num arquivo
  // temporário, lê, depois apaga.
  final tempDir = await getTemporaryDirectory();
  final tempPath = '${tempDir.path}/anki_import_${DateTime.now().microsecondsSinceEpoch}.sqlite';
  final tempFile = File(tempPath);
  await tempFile.writeAsBytes(bytesDoBanco);

  final porBaralho = <String, List<Map<String, String>>>{};
  String? aviso;

  try {
    final db = await openDatabase(tempPath, readOnly: true);
    try {
      // notes.flds = campos da nota, separados pelo caractere 0x1f.
      final notas = await db.rawQuery('SELECT flds FROM notes');
      final nomeBaralho = nomeArquivo.replaceAll(RegExp(r'\.(apkg|zip)$', caseSensitive: false), '');

      for (final nota in notas) {
        final flds = (nota['flds'] as String?) ?? '';
        final campos = flds.split('\u001f');
        if (campos.isEmpty) continue;
        final frente = _limparCampoAnki(campos[0]);
        final verso = campos.length > 1 ? _limparCampoAnki(campos[1]) : '';
        if (frente.isEmpty) continue;
        porBaralho.putIfAbsent(nomeBaralho, () => []).add({'front': frente, 'back': verso});
      }

      if (porBaralho.isEmpty) {
        aviso = 'Nenhum card com conteúdo reconhecível foi encontrado neste .apkg.';
      }
    } finally {
      await db.close();
    }
  } finally {
    if (await tempFile.exists()) {
      await tempFile.delete();
    }
  }

  return ResultadoApkg(porBaralho, aviso: aviso);
}
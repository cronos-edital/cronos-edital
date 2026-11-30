import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../db/database_helper.dart';
import '../modelos/questao.dart';

/// Importa questões de um arquivo JSON para o banco local (issue #36).
///
/// Formato documentado em `docs/questoes/formato-importacao.md`. O arquivo
/// vem de fora do app, então cada questão é validada e só as colunas do
/// modelo chegam ao SQLite.
class ImportacaoQuestoesService {
  ImportacaoQuestoesService({DatabaseHelper? db})
    : _db = db ?? DatabaseHelper.instance;

  final DatabaseHelper _db;

  static const String formato = 'cronos-questoes';
  static const int versao = 1;
  static const int maxQuestoes = 5000;
  static const int maxCaracteres = 5 * 1024 * 1024;
  static const int minAlternativas = 2;
  static const int maxAlternativas = 10;

  Future<ResultadoImportacao> importar(String texto) async {
    if (texto.length > maxCaracteres) {
      throw const FormatException('Arquivo de questões grande demais (5 MB).');
    }
    final Object? dados;
    try {
      dados = jsonDecode(texto);
    } on FormatException {
      throw const FormatException('O arquivo não é um JSON válido.');
    }
    final lista = _extrairLista(dados);
    if (lista.length > maxQuestoes) {
      throw const FormatException(
        'O arquivo tem mais de $maxQuestoes questões; divida em partes.',
      );
    }

    var importadas = 0;
    var duplicadas = 0;
    var invalidas = 0;
    final db = await _db.database;
    final agora = DateTime.now().toUtc();
    await db.transaction((txn) async {
      for (final item in lista) {
        final questao = questaoDoJson(item, criadaEm: agora);
        if (questao == null) {
          invalidas++;
          continue;
        }
        final existente = await txn.query(
          'questoes',
          columns: ['id'],
          where: 'id = ?',
          whereArgs: [questao.id],
        );
        if (existente.isNotEmpty) {
          duplicadas++;
          continue;
        }
        await txn.insert('questoes', questao.paraMapa());
        importadas++;
      }
    });
    return ResultadoImportacao(
      importadas: importadas,
      duplicadas: duplicadas,
      invalidas: invalidas,
    );
  }

  static List<Object?> _extrairLista(Object? dados) {
    if (dados is List) return dados;
    if (dados is Map &&
        dados['formato'] == formato &&
        dados['versao'] == versao &&
        dados['questoes'] is List) {
      return dados['questoes'] as List;
    }
    throw const FormatException(
      'Arquivo não reconhecido: use uma lista de questões ou '
      '{"formato": "cronos-questoes", "versao": 1, "questoes": [...]}.',
    );
  }

  /// Converte um item do arquivo em [Questao], ou `null` se for inválido.
  static Questao? questaoDoJson(Object? item, {DateTime? criadaEm}) {
    if (item is! Map) return null;
    String? texto(String campo) {
      final valor = item[campo];
      if (valor == null) return '';
      if (valor is String) return valor.trim();
      if (valor is num) return valor.toString();
      return null;
    }

    final campos = <String, String>{};
    for (final campo in const [
      'banca',
      'ano',
      'concurso',
      'materia',
      'topico',
      'enunciado',
      'comentario',
    ]) {
      final valor = texto(campo);
      if (valor == null) return null;
      campos[campo] = valor;
    }
    if (campos['enunciado']!.isEmpty) return null;

    final brutas = item['alternativas'];
    if (brutas is! List ||
        brutas.length < minAlternativas ||
        brutas.length > maxAlternativas) {
      return null;
    }
    final alternativas = <String>[];
    for (final alternativa in brutas) {
      if (alternativa is! String || alternativa.trim().isEmpty) return null;
      alternativas.add(alternativa.trim());
    }

    final gabarito = _lerGabarito(item['gabarito']);
    if (gabarito == null || gabarito < 0 || gabarito >= alternativas.length) {
      return null;
    }

    final idInformado = item['id'];
    final String id;
    if (idInformado is String && idInformado.trim().isNotEmpty) {
      id = idInformado.trim();
    } else if (idInformado == null) {
      id = _idPorConteudo(campos, alternativas);
    } else {
      return null;
    }

    return Questao(
      id: id,
      banca: campos['banca']!,
      ano: campos['ano']!,
      concurso: campos['concurso']!,
      materia: campos['materia']!,
      topico: campos['topico']!,
      enunciado: campos['enunciado']!,
      alternativas: alternativas,
      gabarito: gabarito,
      comentario: campos['comentario']!,
      createdAt: criadaEm,
    );
  }

  /// Índice 0-based, ou letra (`"A"` = 0, `"b"` = 1...).
  static int? _lerGabarito(Object? valor) {
    if (valor is int) return valor;
    if (valor is String && RegExp(r'^[A-Za-z]$').hasMatch(valor.trim())) {
      return valor.trim().toUpperCase().codeUnitAt(0) - 65;
    }
    return null;
  }

  /// Sem `id` no arquivo, o mesmo conteúdo gera o mesmo id: reimportar o
  /// arquivo não duplica questões.
  static String _idPorConteudo(
    Map<String, String> campos,
    List<String> alternativas,
  ) {
    final chave = jsonEncode([
      campos['banca'],
      campos['ano'],
      campos['concurso'],
      campos['materia'],
      campos['topico'],
      campos['enunciado'],
      alternativas,
    ]);
    return 'imp_${sha256.convert(utf8.encode(chave)).toString().substring(0, 24)}';
  }
}

class ResultadoImportacao {
  const ResultadoImportacao({
    required this.importadas,
    required this.duplicadas,
    required this.invalidas,
  });

  final int importadas;
  final int duplicadas;
  final int invalidas;
}

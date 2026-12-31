import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../db/database_helper.dart';
import '../modelos/questao.dart';
import 'identificador_instalacao.dart';

/// Backup local do banco de questões e cadernos salvos (issue #34),
/// identificado pelo código de instalação deste aparelho.
///
/// Não há integração direta com a API do Google Drive: isso exigiria um
/// Client ID OAuth 2.0 registrado no Google Cloud Console (bloqueio de
/// credenciais, mesma natureza da issue #16 -- ver comentário na #34).
/// Em vez disso, o backup é gravado como arquivo local e o app oferece
/// "Enviar para o Google Drive" através do share nativo do Android, que
/// já inclui o Google Drive como destino quando o app está instalado --
/// sem precisar de nenhuma credencial própria.
class BackupLicencaService {
  BackupLicencaService({
    DatabaseHelper? db,
    IdentificadorInstalacao? identificador,
    Future<Directory> Function()? resolverDiretorio,
  }) : _db = db ?? DatabaseHelper.instance,
       _identificador = identificador ?? const IdentificadorInstalacao(),
       _resolverDiretorio =
           resolverDiretorio ?? getApplicationDocumentsDirectory;

  final DatabaseHelper _db;
  final IdentificadorInstalacao _identificador;
  final Future<Directory> Function() _resolverDiretorio;

  static const int versaoFormato = 1;

  /// Gera o backup só em memória (nome sugerido + JSON). Não toca o disco,
  /// então funciona também no navegador, onde não há pasta de documentos.
  Future<({String nome, String conteudo})> gerarBackup() async {
    final db = await _db.database;
    final questoes = await db.query('questoes');
    final cadernos = await db.query('cadernos');
    final deviceCode = await _identificador.codigo();

    final conteudo = <String, Object?>{
      'versaoFormato': versaoFormato,
      'deviceCode': deviceCode,
      'criadoEm': DateTime.now().toUtc().toIso8601String(),
      'questoes': questoes,
      'cadernos': cadernos,
    };

    final carimbo = DateTime.now().toUtc().toIso8601String().replaceAll(
      RegExp(r'[:.]'),
      '-',
    );
    return (
      nome: 'backup-banco-questoes-${deviceCode.substring(0, 8)}-$carimbo.json',
      conteudo: jsonEncode(conteudo),
    );
  }

  /// Gera o backup e grava num arquivo local. Retorna o caminho do
  /// arquivo criado, pronto para ser compartilhado (ex.: pro Google
  /// Drive) pela tela que chamou este serviço.
  Future<File> criarBackup() async {
    final gerado = await gerarBackup();
    final diretorio = await _resolverDiretorio();
    final arquivo = File(p.join(diretorio.path, gerado.nome));
    await arquivo.writeAsString(gerado.conteudo);
    return arquivo;
  }

  /// Restaura questões e cadernos de um arquivo de backup. Ignora
  /// silenciosamente registros com `id` já existente (mesma semântica de
  /// idempotência usada no resto do app) -- restaurar duas vezes o mesmo
  /// backup não duplica nada.
  ///
  /// Lança [FormatException] se o arquivo não for um backup reconhecido
  /// (versão de formato ausente ou incompatível).
  Future<ResultadoRestauracao> restaurarBackup(File arquivo) async =>
      restaurarDeTexto(await arquivo.readAsString());

  /// Igual a [restaurarBackup], a partir do texto já lido (necessário no
  /// navegador, onde o arquivo escolhido não é um `File`).
  Future<ResultadoRestauracao> restaurarDeTexto(String texto) async {
    final dados = jsonDecode(texto);
    if (dados is! Map || dados['versaoFormato'] != versaoFormato) {
      throw const FormatException(
        'Arquivo não é um backup reconhecido do Banco de Questões.',
      );
    }

    final db = await _db.database;
    var questoesRestauradas = 0;
    var cadernosRestaurados = 0;
    var registrosInvalidos = 0;

    // O arquivo vem de fora do app (Drive, e-mail, outro aparelho): cada
    // linha passa pelo modelo e só as colunas conhecidas chegam ao SQL.
    await db.transaction((txn) async {
      final questoes = dados['questoes'];
      for (final linha in questoes is List ? questoes : const []) {
        final questao = _questaoValida(linha);
        if (questao == null) {
          registrosInvalidos++;
          continue;
        }
        final existente = await txn.query(
          'questoes',
          where: 'id = ?',
          whereArgs: [questao.id],
        );
        if (existente.isNotEmpty) continue;
        await txn.insert('questoes', questao.paraMapa());
        questoesRestauradas++;
      }

      final cadernos = dados['cadernos'];
      for (final linha in cadernos is List ? cadernos : const []) {
        final caderno = _cadernoValido(linha);
        if (caderno == null) {
          registrosInvalidos++;
          continue;
        }
        final existente = await txn.query(
          'cadernos',
          where: 'id = ?',
          whereArgs: [caderno.id],
        );
        if (existente.isNotEmpty) continue;
        await txn.insert('cadernos', caderno.paraMapa());
        cadernosRestaurados++;
      }
    });

    return ResultadoRestauracao(
      deviceCodeOrigem: dados['deviceCode'] as String? ?? '',
      questoesRestauradas: questoesRestauradas,
      cadernosRestaurados: cadernosRestaurados,
      registrosInvalidos: registrosInvalidos,
    );
  }

  static Questao? _questaoValida(Object? linha) {
    if (linha is! Map) return null;
    try {
      final questao = Questao.fromMapa(Map<String, Object?>.from(linha));
      if (questao.id.isEmpty ||
          questao.enunciado.trim().isEmpty ||
          !questao.alternativaGabaritoValida) {
        return null;
      }
      return questao;
    } on TypeError {
      return null;
    } on FormatException {
      return null;
    }
  }

  static Caderno? _cadernoValido(Object? linha) {
    if (linha is! Map) return null;
    try {
      final caderno = Caderno.fromMapa(Map<String, Object?>.from(linha));
      if (caderno.id.isEmpty || caderno.nome.trim().isEmpty) return null;
      return caderno;
    } on TypeError {
      return null;
    }
  }
}

class ResultadoRestauracao {
  const ResultadoRestauracao({
    required this.deviceCodeOrigem,
    required this.questoesRestauradas,
    required this.cadernosRestaurados,
    this.registrosInvalidos = 0,
  });

  final String deviceCodeOrigem;
  final int questoesRestauradas;
  final int cadernosRestaurados;

  /// Linhas do arquivo descartadas por tipo, campo obrigatório ou gabarito
  /// inválido.
  final int registrosInvalidos;
}

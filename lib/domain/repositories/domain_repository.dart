import 'dart:convert';

import '../../db/app_storage.dart';
import '../../db/database_helper.dart';
import '../models/concurso.dart';
import '../models/domain_parse_exception.dart';
import '../models/materia.dart';
import '../models/questao.dart';
import '../models/sessao.dart';
import '../models/simulado.dart';
import '../models/subtopico.dart';
import '../models/topico.dart';

typedef DomainFactory<T> = T Function(Map<String, dynamic> json);

class DomainRepository {
  final AppStorage _storage;
  final DatabaseHelper _database;

  const DomainRepository._(this._storage, this._database);

  static Future<DomainRepository> create() async {
    return DomainRepository._(
      await AppStorage.getInstance(),
      DatabaseHelper.instance,
    );
  }

  Future<List<Concurso>> listarConcursos() async {
    final rows = await _database.getConcursos();
    return List<Concurso>.unmodifiable(rows.map(Concurso.fromJson));
  }

  Future<List<Materia>> listarMaterias() async {
    final db = await _database.database;
    final rows = await db.query('materias');
    return List<Materia>.unmodifiable(
      rows.map((row) => Materia.fromJson(Map<String, dynamic>.from(row))),
    );
  }

  Future<List<Sessao>> listarSessoes() async {
    final rows = await _database.getSessoes();
    return List<Sessao>.unmodifiable(rows.map(Sessao.fromJson));
  }

  Future<List<Topico>> listarTopicos() {
    return _lerColecao('ct_topicos', Topico.fromJson);
  }

  Future<List<Subtopico>> listarSubtopicos() {
    return _lerColecao('ct_subtopicos', Subtopico.fromJson);
  }

  Future<List<Questao>> listarQuestoes() {
    return _lerColecao('ct_questoes', Questao.fromJson);
  }

  Future<List<Simulado>> listarSimulados() {
    return _lerColecao('ct_simulados', Simulado.fromJson);
  }

  /// Carrega somente a página solicitada de uma coleção de domínio.
  /// Use esta API em listas longas para evitar decode e alocação da coleção
  /// completa antes de a interface precisar dos itens.
  Future<List<T>> listarPagina<T>(
    String key,
    DomainFactory<T> factory, {
    required int limite,
    int deslocamento = 0,
  }) async {
    final records = await _database.lerPaginaColecaoDominios(
      key,
      limite: limite,
      deslocamento: deslocamento,
    );
    final result = <T>[];
    for (var index = 0; index < records.length; index++) {
      final record = records[index];
      if (record is! Map) {
        throw DomainParseException(
          entity: key,
          field: '[${deslocamento + index}]',
          message: 'registro deve ser um objeto JSON',
        );
      }
      result.add(factory(Map<String, dynamic>.from(record)));
    }
    return List<T>.unmodifiable(result);
  }

  Future<void> salvarSimulados(Iterable<Simulado> simulados) async {
    await _storage.setString(
      'ct_simulados',
      jsonEncode(simulados.map((simulado) => simulado.toJson()).toList()),
    );
  }

  Future<Concurso?> atualizarContarEstatisticas({
    required String concursoId,
    required bool valor,
  }) async {
    final concursos = (await listarConcursos()).toList();
    final index = concursos.indexWhere((concurso) => concurso.id == concursoId);
    if (index < 0) return null;

    final atualizado = concursos[index].copyWith(contarEstatisticas: valor);
    concursos[index] = atualizado;
    await _salvarConcursos(concursos);
    return atualizado;
  }

  Future<Concurso?> atualizarConfiguracoesConcurso({
    required String concursoId,
    required bool preEdital,
    required DateTime? dataProva,
  }) async {
    final concursos = (await listarConcursos()).toList();
    final index = concursos.indexWhere((concurso) => concurso.id == concursoId);
    if (index < 0) return null;

    final atual = concursos[index];
    final atualizado = Concurso(
      id: atual.id,
      nome: atual.nome,
      banca: atual.banca,
      logoBase64: atual.logoBase64,
      logoEmoji: atual.logoEmoji,
      contarEstatisticas: atual.contarEstatisticas,
      preEdital: preEdital,
      dataProva: preEdital ? null : dataProva,
      extras: atual.extras,
    );
    concursos[index] = atualizado;

    await _salvarConcursos(concursos);
    return atualizado;
  }

  Future<bool> atualizarTopicoEstudado(String topicoId, bool estudado) async {
    final topicos = (await listarTopicos()).toList();
    final index = topicos.indexWhere((topico) => topico.id == topicoId);
    if (index < 0) return false;
    topicos[index] = topicos[index].copyWith(estudado: estudado);
    await _storage.setString(
      'ct_topicos',
      jsonEncode(topicos.map((topico) => topico.toJson()).toList()),
    );
    return true;
  }

  Future<bool> atualizarSubtopicoEstudado(
    String subtopicoId,
    bool estudado,
  ) async {
    final subtopicos = (await listarSubtopicos()).toList();
    final index = subtopicos.indexWhere(
      (subtopico) => subtopico.id == subtopicoId,
    );
    if (index < 0) return false;
    subtopicos[index] = subtopicos[index].copyWith(estudado: estudado);
    await _storage.setString(
      'ct_subtopicos',
      jsonEncode(subtopicos.map((subtopico) => subtopico.toJson()).toList()),
    );
    return true;
  }

  /// Ponte temporária para coleções ainda não modeladas nesta issue.
  /// O parsing fica na camada de dados e a UI recebe somente registros já validados como objetos.
  Future<List<Map<String, dynamic>>> listarRegistrosLegados(String key) async {
    final records = await _storage.lerListaJsonProtegida(
      key,
      origem: 'DomainRepository.listarRegistrosLegados[$key]',
    );
    final result = <Map<String, dynamic>>[];
    for (var index = 0; index < records.length; index++) {
      final record = records[index];
      if (record is! Map) {
        throw DomainParseException(
          entity: key,
          field: '[$index]',
          message: 'registro deve ser um objeto JSON',
        );
      }
      result.add(Map<String, dynamic>.from(record));
    }
    return List<Map<String, dynamic>>.unmodifiable(result);
  }

  Future<Map<String, dynamic>> lerConfiguracaoJson(String key) async {
    final raw = _storage.getString(key);
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        throw FormatException('$key deve conter um objeto JSON');
      }
      return Map<String, dynamic>.from(decoded);
    } catch (error) {
      throw DomainParseException(
        entity: 'Configuracao',
        field: key,
        message: 'JSON inválido: $error',
      );
    }
  }

  Future<void> salvarConfiguracaoJson(
    String key,
    Map<String, dynamic> value,
  ) async {
    await _storage.setString(key, jsonEncode(value));
  }

  Future<void> _salvarConcursos(Iterable<Concurso> concursos) async {
    await _storage.setString(
      'ct_concursos',
      jsonEncode(concursos.map((concurso) => concurso.toJson()).toList()),
    );
  }

  Future<List<T>> _lerColecao<T>(String key, DomainFactory<T> factory) async {
    final records = await _storage.lerListaJsonProtegida(
      key,
      origem: 'DomainRepository.$key',
    );
    final result = <T>[];

    for (var index = 0; index < records.length; index++) {
      final record = records[index];
      if (record is! Map) {
        throw DomainParseException(
          entity: key,
          field: '[$index]',
          message: 'registro deve ser um objeto JSON',
        );
      }
      result.add(factory(Map<String, dynamic>.from(record)));
    }

    return List<T>.unmodifiable(result);
  }
}

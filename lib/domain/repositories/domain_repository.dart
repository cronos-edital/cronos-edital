import '../../db/app_storage.dart';
import '../../db/database_helper.dart';
import '../models/concurso.dart';
import '../models/domain_parse_exception.dart';
import '../models/materia.dart';
import '../models/questao.dart';
import '../models/sessao.dart';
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
    return List.unmodifiable(rows.map(Concurso.fromJson));
  }

  Future<List<Materia>> listarMaterias() async {
    final db = await _database.database;
    final rows = await db.query('materias');
    return List.unmodifiable(
      rows.map((row) => Materia.fromJson(Map<String, dynamic>.from(row))),
    );
  }

  Future<List<Sessao>> listarSessoes() async {
    final rows = await _database.getSessoes();
    return List.unmodifiable(rows.map(Sessao.fromJson));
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

  Future<List<T>> _lerColecao<T>(
    String key,
    DomainFactory<T> factory,
  ) async {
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

    return List.unmodifiable(result);
  }
}

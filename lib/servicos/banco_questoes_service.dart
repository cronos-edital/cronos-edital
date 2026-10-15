import '../db/database_helper.dart';
import '../modelos/questao.dart';

/// Acesso ao banco local de questões e cadernos salvos (issue #34).
///
/// Tudo fica no mesmo SQLite local já usado pelo resto do app -- sem
/// sincronização de nuvem nova: as questões sobrevivem a reinstalação na
/// mesma medida que o restante dos dados locais do app (backup automático
/// do sistema, quando habilitado), não há um serviço de conta dedicado
/// pra isso ainda.
class BancoQuestoesService {
  BancoQuestoesService({DatabaseHelper? db})
    : _db = db ?? DatabaseHelper.instance;

  final DatabaseHelper _db;

  Future<String> adicionarQuestao(Questao questao) async {
    final db = await _db.database;
    await db.insert('questoes', questao.paraMapa());
    return questao.id;
  }

  Future<void> excluirQuestao(String id) async {
    final db = await _db.database;
    await db.delete('questoes', where: 'id = ?', whereArgs: [id]);
  }

  /// Lista questões que combinam com [filtro]. Campos vazios do filtro não
  /// restringem a busca (filtro totalmente vazio = todas as questões).
  Future<List<Questao>> listarQuestoes({
    FiltroQuestoes filtro = const FiltroQuestoes(),
  }) async {
    final db = await _db.database;
    final condicoes = <String>[];
    final argumentos = <Object?>[];
    void adicionar(String coluna, String valor) {
      if (valor.isEmpty) return;
      condicoes.add('$coluna = ?');
      argumentos.add(valor);
    }

    adicionar('banca', filtro.banca);
    adicionar('ano', filtro.ano);
    adicionar('concurso', filtro.concurso);
    adicionar('materia', filtro.materia);
    adicionar('topico', filtro.topico);

    final linhas = await db.query(
      'questoes',
      where: condicoes.isEmpty ? null : condicoes.join(' AND '),
      whereArgs: condicoes.isEmpty ? null : argumentos,
      orderBy: 'createdAt DESC',
    );
    return linhas.map(Questao.fromMapa).toList();
  }

  /// Valores distintos já cadastrados numa coluna de filtro, pra popular
  /// os seletores da UI sem o usuário ter que digitar tudo de novo.
  Future<List<String>> valoresDistintos(String coluna) async {
    const colunasPermitidas = {'banca', 'ano', 'concurso', 'materia', 'topico'};
    if (!colunasPermitidas.contains(coluna)) {
      throw ArgumentError('Coluna de filtro inválida: $coluna');
    }
    final db = await _db.database;
    final linhas = await db.query(
      'questoes',
      distinct: true,
      columns: [coluna],
      where: "$coluna <> ''",
      orderBy: coluna,
    );
    return linhas.map((linha) => linha[coluna] as String).toList();
  }

  Future<String> salvarCaderno(String nome, FiltroQuestoes filtro) async {
    final db = await _db.database;
    final id = 'caderno_${DateTime.now().microsecondsSinceEpoch}';
    final caderno = Caderno(id: id, nome: nome, filtro: filtro);
    await db.insert('cadernos', caderno.paraMapa());
    return id;
  }

  Future<void> excluirCaderno(String id) async {
    final db = await _db.database;
    await db.delete('cadernos', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Caderno>> listarCadernos() async {
    final db = await _db.database;
    final linhas = await db.query('cadernos', orderBy: 'createdAt DESC');
    return linhas.map(Caderno.fromMapa).toList();
  }
}

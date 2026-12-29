import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import 'sync_schema.dart';

/// JSON canônico (chaves ordenadas) para hash estável entre aparelhos.
String jsonCanonico(Object? valor) => jsonEncode(_ordenar(valor));

Object? _ordenar(Object? v) {
  if (v is Map) {
    final chaves = v.keys.map((k) => k.toString()).toList()..sort();
    return {for (final k in chaves) k: _ordenar(v[k])};
  }
  if (v is List) return v.map(_ordenar).toList();
  return v;
}

String hashRegistro(Map<String, dynamic> registro) =>
    sha256.convert(utf8.encode(jsonCanonico(registro))).toString();

/// Leitura/escrita de um registro de uma coleção sincronizada.
abstract class RecordAdapter {
  Future<Map<String, dynamic>?> ler(DatabaseExecutor db, String id);
  Future<void> gravar(DatabaseExecutor db, Map<String, dynamic> registro);
  Future<void> apagar(DatabaseExecutor db, String id);
  Future<bool> existe(DatabaseExecutor db, String id) async =>
      await ler(db, id) != null;
}

class TabelaAdapter extends RecordAdapter {
  TabelaAdapter(this.tabela, this.colunas, {this.fk = const []});

  final String tabela;
  final List<String> colunas;

  /// Colunas de chave estrangeira anuláveis: '' vira NULL ao gravar.
  final List<String> fk;

  @override
  Future<Map<String, dynamic>?> ler(DatabaseExecutor db, String id) async {
    final linhas = await db.query(
      tabela,
      columns: colunas,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (linhas.isEmpty) return null;
    return {
      for (final e in linhas.first.entries)
        if (e.value != null) e.key: e.value,
    };
  }

  @override
  Future<void> gravar(DatabaseExecutor db, Map<String, dynamic> r) async {
    final valores = <String, Object?>{
      for (final c in colunas) c: r[c],
      for (final c in fk)
        if (r[c] == null || r[c].toString().isEmpty) c: null,
    };
    if (tabela == 'sessoes') valores['sincronizado'] = 1;
    final cols = valores.keys.toList();
    final marcas = List.filled(cols.length, '?').join(',');
    final sets = cols.where((c) => c != 'id').map((c) => '$c = excluded.$c');
    // UPSERT em vez de REPLACE: REPLACE apaga a linha e dispararia o
    // ON DELETE CASCADE sobre os filhos.
    await db.rawInsert(
      'INSERT INTO $tabela (${cols.join(',')}) VALUES ($marcas) '
      'ON CONFLICT(id) DO UPDATE SET ${sets.join(',')}',
      [for (final c in cols) valores[c]],
    );
  }

  @override
  Future<void> apagar(DatabaseExecutor db, String id) async {
    await db.delete(tabela, where: 'id = ?', whereArgs: [id]);
  }
}

class DominioAdapter extends RecordAdapter {
  DominioAdapter(this.colecao);

  final String colecao;

  @override
  Future<Map<String, dynamic>?> ler(DatabaseExecutor db, String id) async {
    final linhas = await db.query(
      'domain_records',
      columns: ['payload'],
      where: 'collection = ? AND recordId = ?',
      whereArgs: [colecao, id],
      limit: 1,
    );
    if (linhas.isEmpty) return null;
    final dado = jsonDecode(linhas.first['payload']! as String);
    return dado is Map ? Map<String, dynamic>.from(dado) : null;
  }

  @override
  Future<void> gravar(DatabaseExecutor db, Map<String, dynamic> r) async {
    final id = r['id'].toString();
    final existente = await db.query(
      'domain_records',
      columns: ['position'],
      where: 'collection = ? AND recordId = ?',
      whereArgs: [colecao, id],
      limit: 1,
    );
    final payload = jsonEncode(r);
    if (existente.isNotEmpty) {
      await db.update(
        'domain_records',
        {'payload': payload},
        where: 'collection = ? AND recordId = ?',
        whereArgs: [colecao, id],
      );
      return;
    }
    final max = await db.rawQuery(
      'SELECT COALESCE(MAX(position), -1) + 1 AS p FROM domain_records '
      'WHERE collection = ?',
      [colecao],
    );
    await db.insert('domain_records', {
      'collection': colecao,
      'recordId': id,
      'position': max.first['p'],
      'payload': payload,
    });
  }

  @override
  Future<void> apagar(DatabaseExecutor db, String id) async {
    await db.delete(
      'domain_records',
      where: 'collection = ? AND recordId = ?',
      whereArgs: [colecao, id],
    );
  }
}

RecordAdapter adapterDaColecao(String logico) {
  switch (logico) {
    case 'ct_concursos':
      return TabelaAdapter('concursos', const [
        'id',
        'nome',
        'banca',
        'logoBase64',
        'logoEmoji',
        'updatedAt',
        'payload',
      ]);
    case 'ct_materias':
      return TabelaAdapter('materias', const [
        'id',
        'concursoId',
        'nome',
        'updatedAt',
        'vinculoId',
      ]);
    case 'ct_sessoes':
      return TabelaAdapter(
        'sessoes',
        const [
          'id',
          'concursoId',
          'concursoNome',
          'materiaId',
          'materiaNome',
          'topicoId',
          'data',
          'horaInicio',
          'duracaoSegundos',
          'origem',
          'updatedAt',
        ],
        fk: const ['concursoId', 'materiaId'],
      );
    case 'ct_questoes':
      return TabelaAdapter('questoes', const [
        'id',
        'banca',
        'ano',
        'concurso',
        'materia',
        'topico',
        'enunciado',
        'alternativas',
        'gabarito',
        'comentario',
        'createdAt',
      ]);
    default:
      return DominioAdapter(colecaoRealDominio(logico));
  }
}

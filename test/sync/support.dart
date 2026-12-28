import 'dart:typed_data';

import 'package:cronos_edital/db/database_helper.dart';
import 'package:cronos_edital/sync/core/sync_engine.dart';
import 'package:cronos_edital/sync/core/sync_store.dart';
import 'package:cronos_edital/sync/core/sync_transport.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MemoriaTransport implements SyncTransport {
  final lotes = <String, Map<int, Uint8List>>{};
  Uint8List? snapshot;

  @override
  Future<Map<String, int>> seqsPorDispositivo() async => {
    for (final e in lotes.entries)
      if (e.value.isNotEmpty)
        e.key: e.value.keys.reduce((a, b) => a > b ? a : b),
  };

  @override
  Future<Uint8List?> lerLote(String d, int seq) async => lotes[d]?[seq];

  @override
  Future<void> gravarLote(String d, int seq, Uint8List dados) async =>
      (lotes[d] ??= {})[seq] = dados;

  @override
  Future<Uint8List?> lerSnapshot() async => snapshot;

  @override
  Future<void> gravarSnapshot(Uint8List dados) async => snapshot = dados;

  @override
  Future<void> removerLotesAte(String d, int ate) async =>
      lotes[d]?.removeWhere((seq, _) => seq <= ate);

  final arquivos = <String, Uint8List>{};

  @override
  Future<Set<String>> listarArquivos() async => arquivos.keys.toSet();

  @override
  Future<Uint8List?> lerArquivo(String hash) async => arquivos[hash];

  @override
  Future<void> gravarArquivo(String hash, Uint8List dados) async =>
      arquivos.putIfAbsent(hash, () => dados);
}

class Aparelho {
  Aparelho(this.id, this.db, this.engine, this.store);
  final String id;
  final Database db;
  final SyncEngine engine;
  final SyncStore store;

  Future<ResultadoSync> sync() => engine.sincronizar();

  SyncEngine engineCom(SyncTransport t) =>
      SyncEngine(store: store, transport: t, deviceId: id);

  Future<List<Map<String, Object?>>> q(String sql, [List<Object?>? a]) =>
      db.rawQuery(sql, a);

  Future<Object?> payloadDominio(String colecao, String id) async {
    final r = await db.query(
      'domain_records',
      where: 'collection = ? AND recordId = ?',
      whereArgs: [colecao, id],
    );
    return r.isEmpty ? null : r.first['payload'];
  }
}

int relogioFalso = 1800000000000;

Future<Aparelho> novoAparelho(
  String id,
  MemoriaTransport t, {
  int? agora,
}) async {
  sqfliteFfiInit();
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(singleInstance: false),
  );
  await DatabaseHelper.instance.criarEsquemaParaTesting(db);
  final store = SyncStore(db);
  final engine = SyncEngine(
    store: store,
    transport: t,
    deviceId: id,
    agoraMs: () => agora ?? (relogioFalso += 1000),
  );
  return Aparelho(id, db, engine, store);
}

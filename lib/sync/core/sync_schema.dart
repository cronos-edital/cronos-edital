import 'package:sqflite/sqflite.dart';

import '../protocol/sync_protocol.dart';

/// Coleções cujo armazenamento é uma tabela própria (não `domain_records`).
const Map<String, String> tabelasSincronizadas = {
  'ct_concursos': 'concursos',
  'ct_materias': 'materias',
  'ct_sessoes': 'sessoes',
  'ct_questoes': 'questoes',
};

/// `ct_questoes` também existe como coleção legada em `domain_records`.
const colecaoQuestoesDominio = 'ct_questoes@dominio';

/// Coleções de `domain_records` que entram na sincronização.
final Set<String> colecoesDominioSincronizadas = {
  for (final nome in SyncProtocol.collections.keys)
    if (!tabelasSincronizadas.containsKey(nome) || nome == 'ct_questoes') nome,
};

/// Todos os nomes lógicos de coleção aceitos em lotes.
final Set<String> colecoesAceitas = {
  ...SyncProtocol.collections.keys,
  colecaoQuestoesDominio,
};

String nomeLogicoDominio(String colecaoReal) =>
    colecaoReal == 'ct_questoes' ? colecaoQuestoesDominio : colecaoReal;

String colecaoRealDominio(String logico) =>
    logico == colecaoQuestoesDominio ? 'ct_questoes' : logico;

/// Tabelas e gatilhos do rastreio de mudanças para sincronização.
///
/// Os gatilhos só registram *quais* registros mudaram (`sync_dirty`); o conteúdo
/// e a decisão de enviar são resolvidos na hora de sincronizar, comparando o
/// hash com o último estado conhecido. Assim reescritas sem mudança real (como
/// apagar e reinserir) não geram ruído. Aplicar lotes remotos liga a trava
/// `sync.applying` em `app_settings`, que silencia os gatilhos.
class SyncSchema {
  SyncSchema._();

  static const _agoraMs =
      'CAST((julianday(\'now\') - 2440587.5) * 86400000 AS INTEGER)';
  static const _semTrava =
      "NOT EXISTS (SELECT 1 FROM app_settings WHERE key = 'sync.applying')";

  static Future<void> criar(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_dirty (
        collection TEXT NOT NULL,
        recordId TEXT NOT NULL,
        at INTEGER NOT NULL,
        PRIMARY KEY (collection, recordId)
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_meta (
        collection TEXT NOT NULL,
        recordId TEXT NOT NULL,
        hlc TEXT NOT NULL,
        deleted INTEGER NOT NULL DEFAULT 0,
        hash TEXT,
        PRIMARY KEY (collection, recordId)
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_outbox (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        op TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_quarantine (
        collection TEXT NOT NULL,
        recordId TEXT NOT NULL,
        op TEXT NOT NULL,
        PRIMARY KEY (collection, recordId)
      )''');

    for (final e in tabelasSincronizadas.entries) {
      final tabela = e.value;
      for (final (sufixo, evento, ref) in const [
        ('ai', 'INSERT', 'NEW'),
        ('au', 'UPDATE', 'NEW'),
        ('ad', 'DELETE', 'OLD'),
      ]) {
        await db.execute('''
          CREATE TRIGGER IF NOT EXISTS sync_${tabela}_$sufixo
          AFTER $evento ON $tabela WHEN $_semTrava
          BEGIN
            INSERT OR REPLACE INTO sync_dirty (collection, recordId, at)
            VALUES ('${e.key}', $ref.id, $_agoraMs);
          END''');
      }
    }

    final lista = colecoesDominioSincronizadas.map((c) => "'$c'").join(',');
    for (final (sufixo, evento, ref) in const [
      ('ai', 'INSERT', 'NEW'),
      ('au', 'UPDATE', 'NEW'),
      ('ad', 'DELETE', 'OLD'),
    ]) {
      await db.execute('''
        CREATE TRIGGER IF NOT EXISTS sync_domain_$sufixo
        AFTER $evento ON domain_records
        WHEN $_semTrava AND $ref.collection IN ($lista)
          AND $ref.recordId NOT LIKE 'position\\_%' ESCAPE '\\'
        BEGIN
          INSERT OR REPLACE INTO sync_dirty (collection, recordId, at)
          VALUES (
            CASE $ref.collection WHEN 'ct_questoes' THEN '$colecaoQuestoesDominio'
              ELSE $ref.collection END,
            $ref.recordId, $_agoraMs);
        END''');
    }
  }

  /// Marca todo registro existente como pendente. Chamado na migração: o
  /// primeiro sync compara hashes, então nada é enviado sem necessidade.
  static Future<void> marcarTudoPendente(DatabaseExecutor db) async {
    for (final e in tabelasSincronizadas.entries) {
      await db.execute(
        "INSERT OR REPLACE INTO sync_dirty (collection, recordId, at) "
        "SELECT '${e.key}', id, $_agoraMs FROM ${e.value}",
      );
    }
    final lista = colecoesDominioSincronizadas.map((c) => "'$c'").join(',');
    await db.execute(
      "INSERT OR REPLACE INTO sync_dirty (collection, recordId, at) "
      "SELECT CASE collection WHEN 'ct_questoes' THEN '$colecaoQuestoesDominio' "
      "ELSE collection END, recordId, $_agoraMs FROM domain_records "
      "WHERE collection IN ($lista) AND recordId NOT LIKE 'position\\_%' ESCAPE '\\'",
    );
  }
}

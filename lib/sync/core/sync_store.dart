import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'hlc.dart';
import 'record_adapters.dart';
import 'sync_op.dart';

/// Coleções só de acréscimo: nunca sobrescrevem um registro já existente.
const colecoesSoAcrescimo = {'ct_sessoes', 'ct_flashcard_log', 'ct_revisoes'};

/// Coleções cujo estado de estudo (`srs`) é mesclado à parte do conteúdo.
const colecoesComSrs = {'ct_flashcards', 'ct_caderno_erros'};

const _ordemColecoes = ['ct_concursos', 'ct_materias'];

class ResultadoAplicacao {
  ResultadoAplicacao({
    this.aplicados = 0,
    this.ignorados = 0,
    this.retidos = 0,
  });
  int aplicados;
  int ignorados;
  int retidos;

  /// Registros aplicados, por coleção.
  final Map<String, int> porColecao = {};

  void contar(String colecao) {
    aplicados++;
    porColecao[colecao] = (porColecao[colecao] ?? 0) + 1;
  }
}

/// Núcleo de sincronização sobre o banco local, independente de transporte.
class SyncStore {
  SyncStore(this.db);

  final Database db;

  static const _chaveTrava = 'sync.applying';
  static const _chaveHlc = 'sync.hlc';

  Future<String?> _config(DatabaseExecutor e, String chave) async {
    final r = await e.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [chave],
    );
    return r.isEmpty ? null : r.first['value'] as String;
  }

  Future<void> _salvarConfig(DatabaseExecutor e, String chave, String v) =>
      e.insert('app_settings', {
        'key': chave,
        'value': v,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<String> configuracao(String chave, {String padrao = ''}) async =>
      await _config(db, chave) ?? padrao;

  Future<void> salvarConfiguracao(String chave, String valor) =>
      _salvarConfig(db, chave, valor);

  Future<void> removerConfiguracao(String chave) =>
      db.delete('app_settings', where: 'key = ?', whereArgs: [chave]);

  /// Esquece o que sabia do serviço de nuvem anterior (contador de lotes,
  /// o que já leu de cada aparelho, fila de envio). Os dados e as versões
  /// dos registros ficam intactos: o próximo envio publica o estado completo
  /// no novo destino.
  Future<void> reiniciarEstadoRemoto() async {
    await db.transaction((txn) async {
      await txn.delete(
        'app_settings',
        where:
            "key = 'sync.seq' OR key = 'sync.snapshotAplicado' "
            "OR key LIKE 'sync.visto.%'",
      );
      await txn.delete('sync_outbox');
    });
  }

  Future<HlcClock> carregarRelogio(
    String deviceId, {
    int Function()? agoraMs,
  }) async {
    final ultimo = Hlc.tentarLer(await _config(db, _chaveHlc));
    return HlcClock(no: deviceId, ultimo: ultimo, agoraMs: agoraMs);
  }

  Future<void> _salvarRelogio(DatabaseExecutor e, HlcClock r) =>
      _salvarConfig(e, _chaveHlc, r.ultimo.toString());

  // ---------------------------------------------------------------- coleta

  /// Converte registros pendentes em ops (fila `sync_outbox`) e atualiza o
  /// estado conhecido. Devolve quantos ops novos foram gerados.
  Future<int> coletarLocal(HlcClock relogio) async {
    var gerados = 0;
    await db.transaction((txn) async {
      final pendentes = await txn.query('sync_dirty', orderBy: 'at ASC');
      for (final linha in pendentes) {
        final colecao = linha['collection']! as String;
        final id = linha['recordId']! as String;
        final at = linha['at']! as int;
        final meta = await _meta(txn, colecao, id);
        final registro = await adapterDaColecao(colecao).ler(txn, id);

        if (registro == null) {
          if (meta == null || meta.apagado) continue;
        } else if (meta != null &&
            !meta.apagado &&
            meta.hash == hashRegistro(registro)) {
          continue;
        }

        var hlc = relogio.carimbar(at);
        final anterior = Hlc.tentarLer(meta?.hlc);
        while (anterior != null && !(hlc > anterior)) {
          hlc = relogio.carimbar(at);
        }
        final op = SyncOp(
          colecao: colecao,
          id: id,
          hlc: hlc.toString(),
          apagado: registro == null,
          payload: registro,
        );
        await _gravarMeta(
          txn,
          colecao,
          id,
          hlc.toString(),
          apagado: registro == null,
          hash: registro == null ? null : hashRegistro(registro),
        );
        await txn.insert('sync_outbox', {'op': jsonEncode(op.toJson())});
        gerados++;
      }
      await txn.delete('sync_dirty');
      await _salvarRelogio(txn, relogio);
    });
    return gerados;
  }

  Future<List<(int, SyncOp)>> outbox() async {
    final linhas = await db.query('sync_outbox', orderBy: 'id ASC');
    return [
      for (final l in linhas)
        (l['id']! as int, SyncOp.deJson(jsonDecode(l['op']! as String))),
    ];
  }

  Future<void> limparOutbox(int ateId) =>
      db.delete('sync_outbox', where: 'id <= ?', whereArgs: [ateId]);

  // -------------------------------------------------------------- aplicação

  Future<ResultadoAplicacao> aplicar(List<SyncOp> ops, HlcClock relogio) async {
    final r = ResultadoAplicacao();
    await db.transaction((txn) async {
      await _salvarConfig(txn, _chaveTrava, '1');
      try {
        final retidos = await txn.query('sync_quarantine');
        await txn.delete('sync_quarantine');
        final todos = [
          for (final l in retidos)
            SyncOp.deJson(jsonDecode(l['op']! as String)),
          ...ops,
        ]..sort(_comparar);
        for (final op in todos) {
          final hlc = Hlc.tentarLer(op.hlc)!;
          relogio.receber(hlc);
          await _aplicarUm(txn, op, r);
        }
        await _salvarRelogio(txn, relogio);
      } finally {
        await txn.delete(
          'app_settings',
          where: 'key = ?',
          whereArgs: [_chaveTrava],
        );
      }
    });
    return r;
  }

  int _comparar(SyncOp a, SyncOp b) {
    int peso(SyncOp o) {
      final i = _ordemColecoes.indexOf(o.colecao);
      return i < 0 ? _ordemColecoes.length : i;
    }

    final p = peso(a).compareTo(peso(b));
    return p != 0 ? p : a.hlc.compareTo(b.hlc);
  }

  Future<void> _aplicarUm(
    DatabaseExecutor txn,
    SyncOp op,
    ResultadoAplicacao r,
  ) async {
    final adapter = adapterDaColecao(op.colecao);
    final meta = await _meta(txn, op.colecao, op.id);
    final local = await adapter.ler(txn, op.id);
    final hlcLocal = meta?.hlc ?? Hlc.zero.toString();
    final remotoVence = op.hlc.compareTo(hlcLocal) > 0;

    if (op.apagado) {
      if (!remotoVence) {
        r.ignorados++;
        return;
      }
      if (local != null) await adapter.apagar(txn, op.id);
      await _gravarMeta(txn, op.colecao, op.id, op.hlc, apagado: true);
      r.contar(op.colecao);
      return;
    }

    final remoto = op.payload!;
    if (meta != null && meta.apagado) {
      if (!remotoVence) {
        r.ignorados++;
        return;
      }
    }

    Map<String, dynamic> resultado;
    if (local == null || (meta != null && meta.apagado)) {
      resultado = remoto;
    } else if (colecoesSoAcrescimo.contains(op.colecao)) {
      // Nunca sobrescreve o que já existe; só registra que o remoto foi visto.
      if (meta == null) {
        await _gravarMeta(
          txn,
          op.colecao,
          op.id,
          op.hlc,
          hash: hashRegistro(local),
        );
      }
      r.ignorados++;
      return;
    } else {
      resultado = remotoVence ? remoto : local;
      if (colecoesComSrs.contains(op.colecao)) {
        resultado = _mesclarSrs(resultado, local, remoto);
      }
    }

    final bloqueio = await _paiAusente(txn, op.colecao, resultado);
    if (bloqueio == _Pai.apagado) {
      await _gravarMeta(txn, op.colecao, op.id, op.hlc, apagado: true);
      r.ignorados++;
      return;
    }
    if (bloqueio == _Pai.ausente) {
      await txn.insert('sync_quarantine', {
        'collection': op.colecao,
        'recordId': op.id,
        'op': jsonEncode(op.toJson()),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      r.retidos++;
      return;
    }

    final igual =
        local != null && hashRegistro(local) == hashRegistro(resultado);
    if (!igual) await adapter.gravar(txn, resultado);
    final gravado = await adapter.ler(txn, op.id) ?? resultado;
    final vencedor = remotoVence ? op.hlc : hlcLocal;
    await _gravarMeta(
      txn,
      op.colecao,
      op.id,
      vencedor,
      hash: hashRegistro(gravado),
    );
    if (igual) {
      r.ignorados++;
    } else {
      r.contar(op.colecao);
    }
  }

  /// Estado de estudo vem do lado com a revisão mais recente, independente de
  /// qual lado venceu no conteúdo (frente/verso/tags).
  Map<String, dynamic> _mesclarSrs(
    Map<String, dynamic> base,
    Map<String, dynamic> local,
    Map<String, dynamic> remoto,
  ) {
    final a = local['srs'];
    final b = remoto['srs'];
    if (a is! Map && b is! Map) return base;
    final Map? escolhido;
    if (a is! Map) {
      escolhido = b as Map;
    } else if (b is! Map) {
      escolhido = a;
    } else {
      final ra = a['lastReview']?.toString() ?? '';
      final rb = b['lastReview']?.toString() ?? '';
      final c = ra.compareTo(rb);
      if (c != 0) {
        escolhido = c > 0 ? a : b;
      } else {
        final na = (a['reviews'] as num?) ?? 0;
        final nb = (b['reviews'] as num?) ?? 0;
        escolhido = na >= nb ? a : b;
      }
    }
    return {...base, 'srs': Map<String, dynamic>.from(escolhido)};
  }

  Future<_Pai> _paiAusente(
    DatabaseExecutor txn,
    String colecao,
    Map<String, dynamic> r,
  ) async {
    Future<_Pai> checar(String colPai, Object? id) async {
      final s = id?.toString() ?? '';
      if (s.isEmpty) return _Pai.ok;
      if (await adapterDaColecao(colPai).existe(txn, s)) return _Pai.ok;
      final m = await _meta(txn, colPai, s);
      return m != null && m.apagado ? _Pai.apagado : _Pai.ausente;
    }

    if (colecao == 'ct_materias') {
      return checar('ct_concursos', r['concursoId']);
    }
    if (colecao == 'ct_sessoes') {
      final a = await checar('ct_concursos', r['concursoId']);
      if (a != _Pai.ok) return a;
      return checar('ct_materias', r['materiaId']);
    }
    return _Pai.ok;
  }

  // ------------------------------------------------------------------ meta

  Future<_Meta?> _meta(DatabaseExecutor e, String colecao, String id) async {
    final l = await e.query(
      'sync_meta',
      where: 'collection = ? AND recordId = ?',
      whereArgs: [colecao, id],
      limit: 1,
    );
    if (l.isEmpty) return null;
    return _Meta(
      l.first['hlc']! as String,
      (l.first['deleted'] as int? ?? 0) == 1,
      l.first['hash'] as String?,
    );
  }

  Future<void> _gravarMeta(
    DatabaseExecutor e,
    String colecao,
    String id,
    String hlc, {
    bool apagado = false,
    String? hash,
  }) => e.insert('sync_meta', {
    'collection': colecao,
    'recordId': id,
    'hlc': hlc,
    'deleted': apagado ? 1 : 0,
    'hash': hash,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  /// Estado completo (registros vivos e lápides) como ops, para snapshots.
  Future<List<SyncOp>> estadoCompleto() async {
    final ops = <SyncOp>[];
    final metas = await db.query('sync_meta');
    for (final m in metas) {
      final c = m['collection']! as String;
      final id = m['recordId']! as String;
      final apagado = (m['deleted'] as int? ?? 0) == 1;
      final reg = apagado ? null : await adapterDaColecao(c).ler(db, id);
      if (!apagado && reg == null) continue;
      ops.add(
        SyncOp(
          colecao: c,
          id: id,
          hlc: m['hlc']! as String,
          apagado: apagado,
          payload: reg,
        ),
      );
    }
    return ops;
  }

  /// Para testes e diagnóstico.
  Future<List<Map<String, Object?>>> pendentes() => db.query('sync_dirty');
}

enum _Pai { ok, ausente, apagado }

class _Meta {
  const _Meta(this.hlc, this.apagado, this.hash);
  final String hlc;
  final bool apagado;
  final String? hash;
}

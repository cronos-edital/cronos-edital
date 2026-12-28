import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../protocol/sync_protocol.dart';
import 'hlc.dart';
import 'sync_op.dart';
import 'sync_store.dart';
import 'sync_transport.dart';

class SyncVersaoIncompativel implements Exception {
  const SyncVersaoIncompativel(this.mensagem);
  final String mensagem;
  @override
  String toString() => mensagem;
}

class SyncLoteInvalido implements Exception {
  const SyncLoteInvalido(this.mensagem);
  final String mensagem;
  @override
  String toString() => 'Lote inválido: $mensagem';
}

class ResultadoSync {
  ResultadoSync({
    this.enviados = 0,
    this.recebidos = 0,
    this.ignorados = 0,
    this.retidos = 0,
    this.lotesBaixados = 0,
  });
  final Map<String, int> enviadosPorColecao = {};
  final Map<String, int> recebidosPorColecao = {};
  int enviados;
  int recebidos;
  int ignorados;
  int retidos;
  int lotesBaixados;

  @override
  String toString() =>
      'enviados=$enviados recebidos=$recebidos ignorados=$ignorados '
      'retidos=$retidos lotes=$lotesBaixados';
}

class SyncEngine {
  SyncEngine({
    required this.store,
    required this.transport,
    required this.deviceId,
    this._agoraMs,
    this.limiteLoteBytes = 4 * 1024 * 1024,
    this.snapshotAposLotes = 200,
  });

  final SyncStore store;
  final SyncTransport transport;
  final String deviceId;
  final int Function()? _agoraMs;
  final int limiteLoteBytes;
  final int snapshotAposLotes;

  static const _chaveSeq = 'sync.seq';
  static String _chaveVisto(String d) => 'sync.visto.$d';

  Future<ResultadoSync> sincronizar() async {
    final resultado = ResultadoSync();
    final relogio = await store.carregarRelogio(deviceId, agoraMs: _agoraMs);
    await store.coletarLocal(relogio);

    final remotos = await transport.seqsPorDispositivo();
    await _iniciarComSnapshot(relogio, resultado, remotos);

    for (final entry in remotos.entries) {
      final dev = entry.key;
      if (dev == deviceId) continue;
      var visto =
          int.tryParse(
            await store.configuracao(_chaveVisto(dev), padrao: '0'),
          ) ??
          0;
      while (visto < entry.value) {
        final seq = visto + 1;
        final bytes = await transport.lerLote(dev, seq);
        if (bytes == null) {
          // Lote removido por snapshot ou ainda não visível: pula adiante só
          // se houver um posterior; senão para e tenta na próxima.
          if (seq < entry.value) {
            visto = seq;
            await store.salvarConfiguracao(_chaveVisto(dev), '$visto');
            continue;
          }
          break;
        }
        final ops = _decodificar(bytes, esperadoDevice: dev, esperadoSeq: seq);
        final r = await store.aplicar(ops, relogio);
        resultado.recebidos += r.aplicados;
        r.porColecao.forEach(
          (c, n) => resultado.recebidosPorColecao[c] =
              (resultado.recebidosPorColecao[c] ?? 0) + n,
        );
        resultado.ignorados += r.ignorados;
        resultado.retidos += r.retidos;
        resultado.lotesBaixados++;
        visto = seq;
        await store.salvarConfiguracao(_chaveVisto(dev), '$visto');
      }
    }

    resultado.enviados = await _enviar(resultado.enviadosPorColecao);
    return resultado;
  }

  Future<void> _iniciarComSnapshot(
    HlcClock relogio,
    ResultadoSync resultado,
    Map<String, int> remotos,
  ) async {
    if (await store.configuracao('sync.snapshotAplicado') == '1') return;
    final bytes = await transport.lerSnapshot();
    if (bytes == null) {
      await store.salvarConfiguracao('sync.snapshotAplicado', '1');
      return;
    }
    final json = _lerJson(bytes);
    final cobre = json['cobre'];
    final ops = _opsDeJson(json);
    final r = await store.aplicar(ops, relogio);
    resultado.recebidos += r.aplicados;
    r.porColecao.forEach(
      (c, n) => resultado.recebidosPorColecao[c] =
          (resultado.recebidosPorColecao[c] ?? 0) + n,
    );
    resultado.ignorados += r.ignorados;
    resultado.retidos += r.retidos;
    if (cobre is Map) {
      for (final e in cobre.entries) {
        final dev = e.key.toString();
        final seq = e.value is int ? e.value as int : 0;
        if (dev == deviceId) continue;
        final atual =
            int.tryParse(
              await store.configuracao(_chaveVisto(dev), padrao: '0'),
            ) ??
            0;
        if (seq > atual) {
          await store.salvarConfiguracao(_chaveVisto(dev), '$seq');
        }
      }
    }
    await store.salvarConfiguracao('sync.snapshotAplicado', '1');
  }

  Future<int> _enviar(Map<String, int> porColecao) async {
    final fila = await store.outbox();
    if (fila.isEmpty) return 0;
    var seq =
        int.tryParse(await store.configuracao(_chaveSeq, padrao: '0')) ?? 0;
    var enviados = 0;
    var bloco = <Map<String, dynamic>>[];
    var tamanho = 0;
    var ultimoId = 0;

    Future<void> descarregar() async {
      if (bloco.isEmpty) return;
      seq++;
      await transport.gravarLote(deviceId, seq, _codificar(seq, bloco));
      await store.salvarConfiguracao(_chaveSeq, '$seq');
      await store.limparOutbox(ultimoId);
      enviados += bloco.length;
      for (final o in bloco) {
        final c = o['c'] as String;
        porColecao[c] = (porColecao[c] ?? 0) + 1;
      }
      bloco = [];
      tamanho = 0;
    }

    for (final (id, op) in fila) {
      final json = op.toJson();
      final t = jsonEncode(json).length;
      if (tamanho + t > limiteLoteBytes && bloco.isNotEmpty) {
        await descarregar();
      }
      bloco.add(json);
      tamanho += t;
      ultimoId = id;
    }
    await descarregar();
    return enviados;
  }

  /// Publica um snapshot do estado atual (inclui lápides) e apaga os lotes
  /// próprios que ele já cobre.
  Future<void> publicarSnapshot() async {
    final relogio = await store.carregarRelogio(deviceId, agoraMs: _agoraMs);
    await store.coletarLocal(relogio);
    final ops = await store.estadoCompleto();
    final remotos = await transport.seqsPorDispositivo();
    final cobre = <String, int>{
      for (final e in remotos.entries) e.key: e.value,
    };
    final seq =
        int.tryParse(await store.configuracao(_chaveSeq, padrao: '0')) ?? 0;
    cobre[deviceId] = seq;
    final doc = {
      'protocolVersion': SyncProtocol.protocolVersion,
      'schemaVersion': SyncProtocol.schemaVersion,
      'deviceId': deviceId,
      'cobre': cobre,
      'ops': [for (final o in ops) o.toJson()],
    };
    await transport.gravarSnapshot(_gzip(doc));
    if (seq > 0) await transport.removerLotesAte(deviceId, seq);
  }

  Future<bool> precisaSnapshot() async {
    final remotos = await transport.seqsPorDispositivo();
    final seq =
        int.tryParse(await store.configuracao(_chaveSeq, padrao: '0')) ?? 0;
    return seq >= snapshotAposLotes ||
        remotos.values.fold<int>(0, (a, b) => a + b) >= snapshotAposLotes;
  }

  // ------------------------------------------------------------- formatação

  Uint8List _codificar(int seq, List<Map<String, dynamic>> ops) => _gzip({
    'protocolVersion': SyncProtocol.protocolVersion,
    'schemaVersion': SyncProtocol.schemaVersion,
    'deviceId': deviceId,
    'seq': seq,
    'ops': ops,
  });

  Uint8List _gzip(Map<String, dynamic> doc) =>
      Uint8List.fromList(GZipEncoder().encode(utf8.encode(jsonEncode(doc))));

  Map<String, dynamic> _lerJson(Uint8List bytes) {
    final Object? json;
    try {
      final texto = utf8.decode(
        GZipDecoder().decodeBytes(bytes),
        allowMalformed: false,
      );
      if (texto.length > SyncProtocol.maxPayloadBytes * 8) {
        throw const SyncLoteInvalido('lote grande demais');
      }
      json = jsonDecode(texto);
    } on SyncLoteInvalido {
      rethrow;
    } catch (_) {
      throw const SyncLoteInvalido('arquivo corrompido');
    }
    if (json is! Map) throw const SyncLoteInvalido('formato inesperado');
    final pv = json['protocolVersion'];
    final sv = json['schemaVersion'];
    if (pv is! int || sv is! int) {
      throw const SyncLoteInvalido('sem versão');
    }
    if (pv > SyncProtocol.protocolVersion || sv > SyncProtocol.schemaVersion) {
      throw const SyncVersaoIncompativel(
        'Os dados foram gravados por uma versão mais nova do app. Atualize o app.',
      );
    }
    return Map<String, dynamic>.from(json);
  }

  List<SyncOp> _opsDeJson(Map<String, dynamic> json) {
    final ops = json['ops'];
    if (ops is! List) throw const SyncLoteInvalido('sem ops');
    try {
      return [for (final o in ops) SyncOp.deJson(o)];
    } on SyncOpInvalido catch (e) {
      throw SyncLoteInvalido(e.motivo);
    }
  }

  List<SyncOp> _decodificar(
    Uint8List bytes, {
    required String esperadoDevice,
    required int esperadoSeq,
  }) {
    final json = _lerJson(bytes);
    if (json['deviceId'] != esperadoDevice || json['seq'] != esperadoSeq) {
      throw const SyncLoteInvalido('identificação do lote não confere');
    }
    return _opsDeJson(json);
  }
}

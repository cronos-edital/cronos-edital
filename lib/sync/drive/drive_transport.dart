import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../arquivos/codec_arquivo.dart';
import '../core/sync_transport.dart';

class DriveErro implements Exception {
  const DriveErro(this.status, this.mensagem);
  final int status;
  final String mensagem;

  bool get autorizacao => status == 401 || status == 403;
  bool get semConexao => status == 0;

  @override
  String toString() => 'Drive ($status): $mensagem';
}

/// Transporte de lotes na pasta oculta do app (`appDataFolder`) do Google Drive.
///
/// Os arquivos ficam todos na raiz dessa pasta, com o nome codificando o tipo:
/// `lote__<aparelho>__<seq>.json.gz` e `snapshot__<hlc>.json.gz`.
class DriveTransport implements SyncTransport {
  DriveTransport({required this.token, http.Client? cliente})
    : _http = cliente ?? http.Client();

  /// Devolve um access token válido (renova se preciso).
  final Future<String> Function() token;
  final http.Client _http;

  static const _api = 'https://www.googleapis.com/drive/v3/files';
  static const _upload = 'https://www.googleapis.com/upload/drive/v3/files';
  static const _timeout = Duration(seconds: 30);
  static const _tempoArquivo = Duration(minutes: 10);

  /// Acima disso o envio usa o protocolo "resumable" do Drive.
  static const limiteMultipart = 4 * 1024 * 1024;

  static final _reLote = RegExp(
    r'^lote__([A-Za-z0-9_-]{1,64})__(\d{1,9})\.json\.gz$',
  );
  static final _reSnapshot = RegExp(r'^snapshot__(.+)\.json\.gz$');

  Future<Map<String, String>> _cabecalhos() async => {
    'Authorization': 'Bearer ${await token()}',
  };

  Future<http.Response> _enviar(
    Future<http.Response> Function(Map<String, String> h) chamada, {
    Duration tempo = _timeout,
  }) async {
    try {
      final r = await chamada(await _cabecalhos()).timeout(tempo);
      if (r.statusCode >= 400) {
        throw DriveErro(r.statusCode, _mensagem(r));
      }
      return r;
    } on DriveErro {
      rethrow;
    } catch (e) {
      throw DriveErro(0, 'sem conexão com o Google Drive');
    }
  }

  String _mensagem(http.Response r) {
    try {
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      return (j['error']?['message'] ?? 'erro').toString();
    } catch (_) {
      return 'erro ${r.statusCode}';
    }
  }

  /// nome → id de arquivo.
  Future<Map<String, String>> _listar() async {
    final arquivos = <String, String>{};
    String? pagina;
    do {
      final uri = Uri.parse(_api).replace(
        queryParameters: {
          'spaces': 'appDataFolder',
          'pageSize': '1000',
          'fields': 'nextPageToken,files(id,name)',
          'pageToken': ?pagina,
        },
      );
      final r = await _enviar((h) => _http.get(uri, headers: h));
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      for (final f in (j['files'] as List? ?? const [])) {
        arquivos[f['name'] as String] = f['id'] as String;
      }
      pagina = j['nextPageToken'] as String?;
    } while (pagina != null);
    return arquivos;
  }

  Future<String> _criar(String nome, Uint8List dados) async {
    const limite = 'cronos-sync-boundary-7f3a';
    final meta = jsonEncode({
      'name': nome,
      'parents': ['appDataFolder'],
    });
    final corpo = BytesBuilder()
      ..add(
        utf8.encode(
          '--$limite\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$meta\r\n'
          '--$limite\r\nContent-Type: application/gzip\r\n\r\n',
        ),
      )
      ..add(dados)
      ..add(utf8.encode('\r\n--$limite--'));
    final uri = Uri.parse('$_upload?uploadType=multipart&fields=id');
    final r = await _enviar(
      (h) => _http.post(
        uri,
        headers: {...h, 'Content-Type': 'multipart/related; boundary=$limite'},
        body: corpo.toBytes(),
      ),
    );
    return (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['id'] as String;
  }

  /// Envio em duas etapas: abre uma sessão (metadados) e manda os bytes.
  Future<void> _criarGrande(String nome, Uint8List dados) async {
    final meta = jsonEncode({
      'name': nome,
      'parents': ['appDataFolder'],
    });
    final abrir = await _enviar(
      (h) => _http.post(
        Uri.parse('$_upload?uploadType=resumable&fields=id'),
        headers: {
          ...h,
          'Content-Type': 'application/json; charset=UTF-8',
          'X-Upload-Content-Type': 'application/octet-stream',
          'X-Upload-Content-Length': '${dados.length}',
        },
        body: meta,
      ),
    );
    final destino = abrir.headers['location'];
    if (destino == null || !destino.startsWith('https://')) {
      throw const DriveErro(0, 'o Drive não devolveu o endereço de envio');
    }
    await _enviar(
      (h) => _http.put(
        Uri.parse(destino),
        headers: {...h, 'Content-Type': 'application/octet-stream'},
        body: dados,
      ),
      tempo: _tempoArquivo,
    );
  }

  Future<Uint8List?> _baixar(String id, {Duration tempo = _timeout}) async {
    try {
      final r = await _enviar(
        (h) => _http.get(Uri.parse('$_api/$id?alt=media'), headers: h),
        tempo: tempo,
      );
      return r.bodyBytes;
    } on DriveErro catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  Future<void> _apagar(String id) async {
    try {
      await _enviar((h) => _http.delete(Uri.parse('$_api/$id'), headers: h));
    } on DriveErro catch (e) {
      if (e.status != 404) rethrow;
    }
  }

  static String _nomeLote(String d, int seq) => 'lote__${d}__$seq.json.gz';

  @override
  Future<Map<String, int>> seqsPorDispositivo() async {
    final maximos = <String, int>{};
    for (final nome in (await _listar()).keys) {
      final m = _reLote.firstMatch(nome);
      if (m == null) continue;
      final seq = int.parse(m.group(2)!);
      final d = m.group(1)!;
      if (seq > (maximos[d] ?? 0)) maximos[d] = seq;
    }
    return maximos;
  }

  @override
  Future<Uint8List?> lerLote(String deviceId, int seq) async {
    final id = (await _listar())[_nomeLote(deviceId, seq)];
    return id == null ? null : _baixar(id);
  }

  @override
  Future<void> gravarLote(String deviceId, int seq, Uint8List dados) async {
    final nome = _nomeLote(deviceId, seq);
    final existente = (await _listar())[nome];
    if (existente != null) return; // reenvio após falha: já publicado
    await _criar(nome, dados);
  }

  @override
  Future<Uint8List?> lerSnapshot() async {
    final snaps =
        (await _listar()).entries
            .where((e) => _reSnapshot.hasMatch(e.key))
            .toList()
          ..sort((a, b) => b.key.compareTo(a.key));
    return snaps.isEmpty ? null : _baixar(snaps.first.value);
  }

  @override
  Future<void> gravarSnapshot(Uint8List dados) async {
    final antes = (await _listar()).entries
        .where((e) => _reSnapshot.hasMatch(e.key))
        .toList();
    final nome =
        'snapshot__${DateTime.now().toUtc().millisecondsSinceEpoch.toString().padLeft(15, '0')}.json.gz';
    await _criar(nome, dados);
    for (final e in antes) {
      await _apagar(e.value);
    }
  }

  static final _reArquivo = RegExp(r'^arq__([0-9a-f]{64})\.bin$');

  @override
  Future<Set<String>> listarArquivos() async => {
    for (final n in (await _listar()).keys)
      if (_reArquivo.firstMatch(n) case final m?) m.group(1)!,
  };

  @override
  Future<Uint8List?> lerArquivo(String hash) async {
    if (!CodecArquivo.hashValido(hash)) return null;
    final id = (await _listar())['arq__$hash.bin'];
    return id == null ? null : _baixar(id, tempo: _tempoArquivo);
  }

  @override
  Future<void> gravarArquivo(String hash, Uint8List dados) async {
    if (!CodecArquivo.hashValido(hash)) {
      throw ArgumentError.value(hash, 'hash', 'SHA-256 inválido');
    }
    final nome = 'arq__$hash.bin';
    if ((await _listar()).containsKey(nome)) return;
    if (dados.length <= limiteMultipart) {
      await _criar(nome, dados);
    } else {
      await _criarGrande(nome, dados);
    }
  }

  @override
  Future<void> removerLotesAte(String deviceId, int ate) async {
    for (final e in (await _listar()).entries) {
      final m = _reLote.firstMatch(e.key);
      if (m == null || m.group(1) != deviceId) continue;
      if (int.parse(m.group(2)!) <= ate) await _apagar(e.value);
    }
  }
}

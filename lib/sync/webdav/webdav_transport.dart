import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../arquivos/codec_arquivo.dart';
import '../core/sync_transport.dart';

class WebDavErro implements Exception {
  const WebDavErro(this.status, this.mensagem);
  final int status;
  final String mensagem;

  bool get autorizacao => status == 401 || status == 403;
  bool get semConexao => status == 0;

  @override
  String toString() => 'WebDAV ($status): $mensagem';
}

/// Transporte de lotes em uma pasta WebDAV (Nextcloud, ownCloud, Synology,
/// Box, qualquer servidor WebDAV). Usa os mesmos nomes de arquivo do
/// transporte do Google Drive, dentro de `<url>/CronosEdital/`.
class WebDavTransport implements SyncTransport {
  WebDavTransport({
    required Uri url,
    required this.usuario,
    required this.senha,
    http.Client? cliente,
    this.nomePasta = 'CronosEdital',
  }) : _base = _normalizar(url),
       _http = cliente ?? http.Client();

  final String usuario;
  final String senha;
  final String nomePasta;
  final Uri _base;
  final http.Client _http;

  static const _timeout = Duration(seconds: 30);
  static const _tempoArquivo = Duration(minutes: 10);

  static final _reLote = RegExp(
    r'^lote__([A-Za-z0-9_-]{1,64})__(\d{1,9})\.json\.gz$',
  );
  static final _reSnapshot = RegExp(r'^snapshot__(.+)\.json\.gz$');

  bool _pastaPronta = false;

  /// Garante barra final e remove consulta/fragmento.
  static Uri _normalizar(Uri u) {
    final caminho = u.path.endsWith('/') ? u.path : '${u.path}/';
    return u.replace(path: caminho, query: '', fragment: '');
  }

  /// Valida o que o usuário digitou. Devolve a mensagem de erro, ou null.
  static String? validarUrl(String texto) {
    final u = Uri.tryParse(texto.trim());
    if (u == null || !u.hasAuthority || u.host.isEmpty) {
      return 'Informe o endereço completo, como https://servidor/remote.php/dav/files/usuario/';
    }
    if (u.scheme != 'https' && u.scheme != 'http') {
      return 'O endereço deve começar com https://';
    }
    return null;
  }

  Uri get _pasta => _base.resolve('$nomePasta/');

  Uri _arquivo(String nome) => _pasta.resolve(Uri.encodeComponent(nome));

  Map<String, String> get _cabecalhos => {
    'Authorization': 'Basic ${base64Encode(utf8.encode('$usuario:$senha'))}',
  };

  Future<http.Response> _chamar(
    String metodo,
    Uri uri, {
    Map<String, String> extras = const {},
    List<int>? corpo,
    Set<int> aceitos = const {},
    Duration tempo = _timeout,
  }) async {
    try {
      final req = http.Request(metodo, uri)
        ..headers.addAll({..._cabecalhos, ...extras});
      if (corpo != null) req.bodyBytes = corpo;
      final r = await http.Response.fromStream(
        await _http.send(req).timeout(tempo),
      ).timeout(tempo);
      if (r.statusCode >= 400 && !aceitos.contains(r.statusCode)) {
        throw WebDavErro(r.statusCode, 'resposta ${r.statusCode}');
      }
      return r;
    } on WebDavErro {
      rethrow;
    } catch (_) {
      throw const WebDavErro(0, 'sem conexão com o servidor WebDAV');
    }
  }

  /// Cria a pasta do app se ainda não existir.
  Future<void> _garantirPasta() async {
    if (_pastaPronta) return;
    // 405 = já existe (padrão do MKCOL); alguns servidores devolvem 301/409.
    final r = await _chamar('MKCOL', _pasta, aceitos: {301, 405, 409});
    if (r.statusCode == 409) {
      throw const WebDavErro(
        409,
        'a pasta pai não existe; confira o endereço informado',
      );
    }
    _pastaPronta = true;
  }

  /// Verifica credenciais e acesso. Lança [WebDavErro] se não funcionar.
  Future<void> testar() async {
    await _garantirPasta();
    await _listar();
  }

  static final _reHref = RegExp(
    r'<(?:\w+:)?href>\s*([^<]+?)\s*</(?:\w+:)?href>',
    caseSensitive: false,
  );

  /// Nomes dos arquivos dentro da pasta do app.
  Future<Set<String>> _listar() async {
    await _garantirPasta();
    final r = await _chamar(
      'PROPFIND',
      _pasta,
      extras: {'Depth': '1', 'Content-Type': 'application/xml; charset=utf-8'},
      corpo: utf8.encode(
        '<?xml version="1.0" encoding="utf-8"?>'
        '<d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/></d:prop>'
        '</d:propfind>',
      ),
    );
    final nomes = <String>{};
    for (final m in _reHref.allMatches(utf8.decode(r.bodyBytes))) {
      var href = m.group(1)!;
      if (href.endsWith('/')) continue; // a própria pasta
      href = href.substring(href.lastIndexOf('/') + 1);
      try {
        nomes.add(Uri.decodeComponent(href));
      } catch (_) {
        // href malformado: ignora
      }
    }
    return nomes;
  }

  Future<Uint8List?> _baixar(String nome, {Duration tempo = _timeout}) async {
    final r = await _chamar(
      'GET',
      _arquivo(nome),
      aceitos: {404},
      tempo: tempo,
    );
    return r.statusCode == 404 ? null : r.bodyBytes;
  }

  /// Envia por um nome temporário e renomeia, para ninguém ler arquivo pela
  /// metade. Se o servidor não suportar MOVE, grava direto.
  Future<void> _gravar(
    String nome,
    Uint8List dados, {
    Duration tempo = _timeout,
  }) async {
    await _garantirPasta();
    final tmp = 'tmp__$nome';
    await _chamar(
      'PUT',
      _arquivo(tmp),
      corpo: dados,
      extras: {'Content-Type': 'application/gzip'},
      tempo: tempo,
    );
    final mover = await _chamar(
      'MOVE',
      _arquivo(tmp),
      extras: {'Destination': _arquivo(nome).toString(), 'Overwrite': 'T'},
      aceitos: {405, 501, 502},
    );
    if (mover.statusCode >= 400) {
      await _chamar(
        'PUT',
        _arquivo(nome),
        corpo: dados,
        extras: {'Content-Type': 'application/gzip'},
        tempo: tempo,
      );
      await _apagar(tmp);
    }
  }

  Future<void> _apagar(String nome) async {
    await _chamar('DELETE', _arquivo(nome), aceitos: {404});
  }

  static String _nomeLote(String d, int seq) => 'lote__${d}__$seq.json.gz';

  @override
  Future<Map<String, int>> seqsPorDispositivo() async {
    final maximos = <String, int>{};
    for (final nome in await _listar()) {
      final m = _reLote.firstMatch(nome);
      if (m == null) continue;
      final seq = int.parse(m.group(2)!);
      final d = m.group(1)!;
      if (seq > (maximos[d] ?? 0)) maximos[d] = seq;
    }
    return maximos;
  }

  @override
  Future<Uint8List?> lerLote(String deviceId, int seq) =>
      _baixar(_nomeLote(deviceId, seq));

  @override
  Future<void> gravarLote(String deviceId, int seq, Uint8List dados) async {
    final nome = _nomeLote(deviceId, seq);
    if ((await _listar()).contains(nome)) return; // reenvio após falha
    await _gravar(nome, dados);
  }

  @override
  Future<Uint8List?> lerSnapshot() async {
    final snaps = (await _listar()).where(_reSnapshot.hasMatch).toList()
      ..sort((a, b) => b.compareTo(a));
    return snaps.isEmpty ? null : _baixar(snaps.first);
  }

  @override
  Future<void> gravarSnapshot(Uint8List dados) async {
    final antes = (await _listar()).where(_reSnapshot.hasMatch).toList();
    final nome =
        'snapshot__${DateTime.now().toUtc().millisecondsSinceEpoch.toString().padLeft(15, '0')}.json.gz';
    await _gravar(nome, dados);
    for (final n in antes) {
      await _apagar(n);
    }
  }

  static final _reArquivo = RegExp(r'^arq__([0-9a-f]{64})\.bin$');

  @override
  Future<Set<String>> listarArquivos() async => {
    for (final n in await _listar())
      if (_reArquivo.firstMatch(n) case final m?) m.group(1)!,
  };

  @override
  Future<Uint8List?> lerArquivo(String hash) {
    if (!CodecArquivo.hashValido(hash)) return Future.value(null);
    return _baixar('arq__$hash.bin', tempo: _tempoArquivo);
  }

  @override
  Future<void> gravarArquivo(String hash, Uint8List dados) async {
    if (!CodecArquivo.hashValido(hash)) {
      throw ArgumentError.value(hash, 'hash', 'SHA-256 inválido');
    }
    final nome = 'arq__$hash.bin';
    if ((await _listar()).contains(nome)) return;
    await _gravar(nome, dados, tempo: _tempoArquivo);
  }

  @override
  Future<void> removerLotesAte(String deviceId, int ate) async {
    for (final nome in await _listar()) {
      final m = _reLote.firstMatch(nome);
      if (m == null || m.group(1) != deviceId) continue;
      if (int.parse(m.group(2)!) <= ate) await _apagar(nome);
    }
  }
}

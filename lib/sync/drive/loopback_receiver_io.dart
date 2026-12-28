import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'loopback_contract.dart';

Future<LoopbackReceiver> iniciarLoopbackReceiver() async {
  final servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  return _Receiver(servidor);
}

class _Receiver implements LoopbackReceiver {
  _Receiver(this._servidor) {
    _servidor.listen((req) async {
      // Só aceita o caminho de retorno; ignora favicon etc.
      if (req.uri.path != '/oauth2callback' || _resposta.isCompleted) {
        req.response.statusCode = 404;
        await req.response.close();
        return;
      }
      req.response.headers.contentType = ContentType.html;
      req.response.write(utf8.decode(utf8.encode(_pagina)));
      await req.response.close();
      _resposta.complete(Map<String, String>.from(req.uri.queryParameters));
    });
  }

  final HttpServer _servidor;
  final _resposta = Completer<Map<String, String>>();

  static const _pagina =
      '<!doctype html><meta charset="utf-8"><title>Cronos Edital</title>'
      '<body style="font-family:sans-serif;text-align:center;margin-top:20vh">'
      '<h2>Quase lá</h2><p>Volte ao Cronos Edital para concluir a conexão.</p>';

  @override
  int get porta => _servidor.port;

  @override
  Future<Map<String, String>> aguardar(Duration limite) =>
      _resposta.future.timeout(limite);

  @override
  Future<void> fechar() => _servidor.close(force: true);
}

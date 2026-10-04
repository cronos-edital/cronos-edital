import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('painel administrativo seleciona assinante para envio de edital', () {
    final index = File('web/index.html').readAsStringSync();
    final script = File('web/app.js').readAsStringSync();

    expect(index, contains('id="enviar-notificacao-edital"'));
    expect(index, contains('id="notificacao-destinatario"'));
    expect(script, contains("'Enviar para assinante'"));
    expect(script, contains('abrirEnvioParaAssinante'));
    expect(script, contains('/notificacoes-editais'));
    expect(script, contains("method: 'POST'"));
    expect(script, contains('cronoseditais://premium'));
  });
}

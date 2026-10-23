import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:tracker_editais/servicos/assinante_service.dart';

void main() {
  test('rejeita base que não é HTTPS', () {
    expect(
      () => assinanteServicePara(baseUrl: 'http://cronoseditais.vercel.app'),
      throwsArgumentError,
    );
  });

  test('rejeita base vazia ou com caminho', () {
    expect(() => assinanteServicePara(baseUrl: ''), throwsArgumentError);
    expect(
      () => assinanteServicePara(baseUrl: 'https://exemplo.app/painel'),
      throwsArgumentError,
    );
  });

  test('usa apenas a API canônica da HostGator', () {
    final servico = assinanteServicePara(baseUrl: kPainelAssinanteUrl);
    expect(servico.rotaLogin, 'https://api.tapiocageek.com.br/api/login');
    expect(
      servico.rotaLicenca,
      'https://api.tapiocageek.com.br/api/minha-licenca',
    );
    expect(
      () => assinanteServicePara(baseUrl: 'https://cronoseditais.vercel.app'),
      throwsArgumentError,
    );
  });

  test('rejeita host HTTPS alternativo', () {
    for (final baseUrl in [
      'https://localhost',
      'https://100.115.100.80:8787',
      'https://fedora.tail14818a.ts.net',
      'https://exemplo.app',
    ]) {
      expect(() => assinanteServicePara(baseUrl: baseUrl), throwsArgumentError);
    }
  });

  test('mantém o padding do cookie de sessão no pedido da licença', () async {
    final cliente = _ClienteFake(
      respostas: <http.Response>[
        http.Response(
          '{"id":7}',
          200,
          headers: const <String, String>{
            'set-cookie': 'sessao=abcDEF123+/==; Max-Age=43200; HttpOnly',
          },
        ),
        http.Response(
          jsonEncode(<String, String>{'codigo': 'token.assinado'}),
          200,
        ),
      ],
    );
    final servico = AssinanteService(
      baseUrl: 'https://exemplo.app',
      cliente: cliente,
    );

    expect(
      await servico.entrar(email: 'usuario@exemplo.app', senha: 'senha'),
      'token.assinado',
    );
    expect(cliente.cookiesEnviados, <String>['sessao=abcDEF123+/==']);
  });
}

class _ClienteFake extends http.BaseClient {
  _ClienteFake({required this.respostas});

  final List<http.Response> respostas;
  final List<String> cookiesEnviados = <String>[];
  int _indice = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final cookie = request.headers['Cookie'];
    if (cookie != null) cookiesEnviados.add(cookie);
    final resposta = respostas[_indice++];
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(resposta.body)),
      resposta.statusCode,
      headers: resposta.headers,
    );
  }
}

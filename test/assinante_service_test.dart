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

  test('monta as rotas de login e licença sobre a base', () {
    final servico = assinanteServicePara(baseUrl: 'https://exemplo.app');
    expect(servico.rotaLogin, 'https://exemplo.app/api/login');
    expect(servico.rotaLicenca, 'https://exemplo.app/api/minha-licenca');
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

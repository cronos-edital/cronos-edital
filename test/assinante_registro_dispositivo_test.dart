import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:tracker_editais/servicos/assinante_service.dart';

void main() {
  group('primeiro login de assinante novo', () {
    test('sem licença no GET, registra o aparelho e reconsulta', () async {
      final cliente = _ClienteFake(
        respostas: <_Resposta>[
          _Resposta(
            200,
            jsonEncode(<String, Object?>{
              'id': 7,
              'nome': 'Assinante Novo',
              'email': 'novo@teste.local',
              'device_hash': null,
              'codigo': null,
            }),
          ),
          _Resposta(
            201,
            jsonEncode(<String, Object?>{
              'deviceCode': 'ABCDEF0123456789_-XYZW',
              'status': 'pendente',
            }),
          ),
          _Resposta(
            200,
            jsonEncode(<String, Object?>{
              'id': 7,
              'device_hash': 'ABCDEF0123456789_-XYZW',
              'codigo': null,
            }),
          ),
        ],
      );
      final servico = _assistente(cliente);

      final resultado = await servico.entrarEOuvenir(
        email: 'novo@teste.local',
        senha: 'senha',
        deviceCode: 'ABCDEF0123456789_-XYZW',
        autorizar: (token) async => false,
      );

      expect(resultado.ativa, isFalse);
      expect(resultado.dispositivoRegistrado, isTrue);
      expect(resultado.aguardandoLiberacao, isTrue);
      expect(resultado.credenciaisRecusadas, isFalse);

      final posts = cliente.pedidos.where(
        (r) => r.method == 'POST' && r.url.path != '/api/login',
      );
      expect(posts.length, 1);
      expect(
        posts.single.url.toString(),
        'https://exemplo.app/api/minha-licenca',
      );
      expect(
        jsonDecode((posts.single as http.Request).body)['deviceCode'],
        'ABCDEF0123456789_-XYZW',
      );
      expect(cliente.pedidos.where((r) => r.method == 'GET').length, 2);
    });

    test('registro idempotente do próprio aparelho segue aguardando', () async {
      final cliente = _ClienteFake(
        respostas: <_Resposta>[
          _Resposta(
            200,
            jsonEncode(<String, Object?>{'device_hash': null, 'codigo': null}),
          ),
          _Resposta(
            200,
            jsonEncode(<String, Object?>{
              'deviceCode': 'ABCDEF0123456789_-XYZW',
              'status': 'ja_registrado',
            }),
          ),
          _Resposta(
            200,
            jsonEncode(<String, Object?>{
              'device_hash': 'ABCDEF0123456789_-XYZW',
              'codigo': null,
            }),
          ),
        ],
      );
      final servico = _assistente(cliente);

      final resultado = await servico.entrarEOuvenir(
        email: 'novo@teste.local',
        senha: 'senha',
        deviceCode: 'ABCDEF0123456789_-XYZW',
        autorizar: (token) async => false,
      );

      expect(resultado.aguardandoLiberacao, isTrue);
      expect(resultado.dispositivoDeOutroUsuario, isFalse);
    });

    test('licença já emitida ativa sem registrar o aparelho de novo', () async {
      final cliente = _ClienteFake(
        respostas: <_Resposta>[
          _Resposta(
            200,
            jsonEncode(<String, Object?>{
              'device_hash': 'ABCDEF0123456789_-XYZW',
              'codigo': 'token.assinado',
            }),
          ),
        ],
      );
      final servico = _assistente(cliente);
      var autorizadoCom = '';

      final resultado = await servico.entrarEOuvenir(
        email: 'assinante@teste.local',
        senha: 'senha',
        deviceCode: 'ABCDEF0123456789_-XYZW',
        autorizar: (token) async {
          autorizadoCom = token;
          return true;
        },
      );

      expect(resultado.ativa, isTrue);
      expect(resultado.dispositivoRegistrado, isFalse);
      expect(autorizadoCom, 'token.assinado');
      expect(
        cliente.pedidos.where(
          (r) => r.method == 'POST' && r.url.path != '/api/login',
        ),
        isEmpty,
      );
    });

    test('aparelho já ligado a outra conta não ativa e diz o motivo', () async {
      final cliente = _ClienteFake(
        respostas: <_Resposta>[
          _Resposta(
            200,
            jsonEncode(<String, Object?>{'device_hash': null, 'codigo': null}),
          ),
          _Resposta(
            409,
            jsonEncode(<String, Object?>{
              'erro': 'Este dispositivo já está vinculado a outra conta.',
              'codigo': 'dispositivo_de_outro_usuario',
            }),
          ),
        ],
      );
      final servico = _assistente(cliente);

      final resultado = await servico.entrarEOuvenir(
        email: 'outro@teste.local',
        senha: 'senha',
        deviceCode: 'ABCDEF0123456789_-XYZW',
        autorizar: (token) async => true,
      );

      expect(resultado.ativa, isFalse);
      expect(resultado.dispositivoDeOutroUsuario, isTrue);
      expect(resultado.aguardandoLiberacao, isFalse);
    });

    test('credencial recusada no login não tenta registrar aparelho', () async {
      final cliente = _ClienteFake(respostas: <_Resposta>[], recusaLogin: true);
      final servico = _assistente(cliente);

      final resultado = await servico.entrarEOuvenir(
        email: 'errado@teste.local',
        senha: 'errada',
        deviceCode: 'ABCDEF0123456789_-XYZW',
        autorizar: (token) async => true,
      );

      expect(resultado.ativa, isFalse);
      expect(resultado.credenciaisRecusadas, isTrue);
      expect(cliente.pedidos.length, 1);
    });

    test(
      'token inválido no aparelho não é registrado como pendência',
      () async {
        final cliente = _ClienteFake(
          respostas: <_Resposta>[
            _Resposta(
              200,
              jsonEncode(<String, Object?>{
                'device_hash': 'ABCDEF0123456789_-XYZW',
                'codigo': 'token.de.outro.aparelho',
              }),
            ),
          ],
        );
        final servico = _assistente(cliente);

        final resultado = await servico.entrarEOuvenir(
          email: 'assinante@teste.local',
          senha: 'senha',
          deviceCode: 'ABCDEF0123456789_-XYZW',
          autorizar: (token) async => false,
        );

        expect(resultado.ativa, isFalse);
        expect(resultado.aguardandoLiberacao, isFalse);
        expect(resultado.dispositivoRegistrado, isFalse);
      },
    );
  });
}

AssinanteService _assistente(_ClienteFake cliente) =>
    AssinanteService(baseUrl: 'https://exemplo.app', cliente: cliente);

class _Resposta {
  _Resposta(this.statusCode, this.body);

  final int statusCode;
  final String body;
}

class _ClienteFake extends http.BaseClient {
  _ClienteFake({required this.respostas, this.recusaLogin = false});

  final List<_Resposta> respostas;
  final bool recusaLogin;
  final List<http.BaseRequest> pedidos = <http.BaseRequest>[];
  int _indice = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    pedidos.add(request);

    if (request.url.path == '/api/login') {
      if (recusaLogin) return _streamed(_Resposta(401, '{"erro":"invalido"}'));
      return _streamed(
        _Resposta(200, '{"id":7}'),
        cabecalhos: const <String, String>{
          'set-cookie': 'sessao=abcDEF123+/==; Max-Age=43200; HttpOnly',
        },
      );
    }

    return _streamed(respostas[_indice++]);
  }

  http.StreamedResponse _streamed(
    _Resposta resposta, {
    Map<String, String> cabecalhos = const <String, String>{},
  }) => http.StreamedResponse(
    Stream<List<int>>.value(utf8.encode(resposta.body)),
    resposta.statusCode,
    headers: cabecalhos,
  );
}

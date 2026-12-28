import 'dart:convert';
import 'dart:io';

import 'package:cronos_edital/sync/drive/google_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Store implements TokenStore {
  String? token;
  @override
  Future<String?> lerRefreshToken() async => token;
  @override
  Future<void> salvarRefreshToken(String t) async => token = t;
  @override
  Future<void> apagar() async => token = null;
}

void main() {
  const config = GoogleOAuthConfig(
    clientId: 'cid.apps.googleusercontent.com',
    clientSecret: 'sec',
  );

  test('desafio PKCE confere com o vetor da RFC 7636', () {
    expect(
      GoogleAuth.desafioPkce('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'),
      'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
    );
  });

  test(
    'login: abre o navegador com PKCE/escopo mínimo, valida state e guarda o refresh',
    () async {
      final store = _Store();
      final posts = <Map<String, String>>[];
      late Uri aberta;
      final auth = GoogleAuth(
        config: config,
        store: store,
        cliente: MockClient((req) async {
          posts.add(req.bodyFields);
          return http.Response(
            jsonEncode({
              'access_token': 'acc1',
              'refresh_token': 'ref1',
              'expires_in': 3600,
            }),
            200,
          );
        }),
        abrirNavegador: (url) async {
          aberta = url;
          // Simula o navegador: o Google redireciona para o loopback.
          final redirect = Uri.parse(url.queryParameters['redirect_uri']!);
          final c = HttpClient();
          final req = await c.getUrl(
            redirect.replace(
              queryParameters: {
                'code': 'cod9',
                'state': url.queryParameters['state'],
              },
            ),
          );
          await (await req.close()).drain<void>();
          c.close();
          return true;
        },
      );
      await auth.conectar();

      expect(
        aberta.queryParameters['scope'],
        'https://www.googleapis.com/auth/drive.appdata',
      );
      expect(aberta.queryParameters['code_challenge_method'], 'S256');
      expect(
        aberta.queryParameters['redirect_uri'],
        startsWith('http://127.0.0.1:'),
      );
      final troca = posts.single;
      expect(troca['code'], 'cod9');
      expect(
        GoogleAuth.desafioPkce(troca['code_verifier']!),
        aberta.queryParameters['code_challenge'],
      );
      expect(troca['redirect_uri'], aberta.queryParameters['redirect_uri']);
      expect(store.token, 'ref1');
      expect(await auth.tokenDeAcesso(), 'acc1'); // sem nova chamada ao Google
      expect(posts.length, 1);
    },
  );

  test('login rejeita state diferente e não grava nada', () async {
    final store = _Store();
    final auth = GoogleAuth(
      config: config,
      store: store,
      cliente: MockClient((_) async => http.Response('{}', 200)),
      abrirNavegador: (url) async {
        final redirect = Uri.parse(url.queryParameters['redirect_uri']!);
        final c = HttpClient();
        final req = await c.getUrl(
          redirect.replace(queryParameters: {'code': 'x', 'state': 'errado'}),
        );
        await (await req.close()).drain<void>();
        c.close();
        return true;
      },
    );
    await expectLater(auth.conectar(), throwsA(isA<GoogleAuthErro>()));
    expect(store.token, isNull);
  });

  test('login sem configuração falha com mensagem clara', () async {
    final auth = GoogleAuth(
      config: const GoogleOAuthConfig(clientId: '', clientSecret: ''),
      store: _Store(),
      abrirNavegador: (_) async => true,
    );
    await expectLater(auth.conectar(), throwsA(isA<GoogleAuthErro>()));
  });

  test(
    'renova o access token expirado e apaga o refresh se for revogado',
    () async {
      final store = _Store()..token = 'ref1';
      var agora = DateTime(2026, 12, 28, 10);
      var chamadas = 0;
      var revogado = false;
      final auth = GoogleAuth(
        config: config,
        store: store,
        agora: () => agora,
        abrirNavegador: (_) async => true,
        cliente: MockClient((req) async {
          chamadas++;
          if (revogado) return http.Response('{"error":"invalid_grant"}', 400);
          expect(req.bodyFields['grant_type'], 'refresh_token');
          return http.Response(
            jsonEncode({'access_token': 'acc$chamadas', 'expires_in': 3600}),
            200,
          );
        }),
      );
      expect(await auth.tokenDeAcesso(), 'acc1');
      expect(await auth.tokenDeAcesso(), 'acc1');
      agora = agora.add(const Duration(hours: 2));
      expect(await auth.tokenDeAcesso(), 'acc2');

      revogado = true;
      agora = agora.add(const Duration(hours: 2));
      await expectLater(
        auth.tokenDeAcesso(),
        throwsA(
          isA<GoogleAuthErro>().having(
            (e) => e.precisaReconectar,
            'reconectar',
            true,
          ),
        ),
      );
      expect(store.token, isNull);
      expect(await auth.conectado, isFalse);
    },
  );

  test(
    'login repete a troca do token enquanto a rede estiver bloqueada (app em segundo plano)',
    () async {
      final store = _Store();
      var tentativas = 0;
      final auth = GoogleAuth(
        config: config,
        store: store,
        esperaEntreTentativas: const Duration(milliseconds: 5),
        cliente: MockClient((req) async {
          if (++tentativas < 4) {
            throw http.ClientException('Failed host lookup');
          }
          return http.Response(
            jsonEncode({
              'access_token': 'a',
              'refresh_token': 'r',
              'expires_in': 3600,
            }),
            200,
          );
        }),
        abrirNavegador: (url) async {
          final redirect = Uri.parse(url.queryParameters['redirect_uri']!);
          final c = HttpClient();
          final req = await c.getUrl(
            redirect.replace(
              queryParameters: {
                'code': 'x',
                'state': url.queryParameters['state'],
              },
            ),
          );
          await (await req.close()).drain<void>();
          c.close();
          return true;
        },
      );
      await auth.conectar();
      expect(tentativas, 4);
      expect(store.token, 'r');
    },
  );

  test(
    'sem rede de verdade: desiste com mensagem que diz o tipo do erro',
    () async {
      final auth = GoogleAuth(
        config: config,
        store: _Store()..token = 'r',
        esperaEntreTentativas: const Duration(milliseconds: 1),
        tentativasDeRede: 3,
        cliente: MockClient((_) async => throw http.ClientException('x')),
        abrirNavegador: (_) async => true,
      );
      await expectLater(
        auth.tokenDeAcesso(),
        throwsA(
          isA<GoogleAuthErro>().having(
            (e) => e.mensagem,
            'msg',
            contains('ClientException'),
          ),
        ),
      );
    },
  );

  test('desconectar apaga o token local mesmo sem rede', () async {
    final store = _Store()..token = 'ref1';
    final auth = GoogleAuth(
      config: config,
      store: store,
      abrirNavegador: (_) async => true,
      cliente: MockClient((_) async => throw http.ClientException('offline')),
    );
    await auth.desconectar();
    expect(store.token, isNull);
  });
}

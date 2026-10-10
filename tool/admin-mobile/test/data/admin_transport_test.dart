import 'dart:async';
import 'dart:convert';

import 'package:admin_mobile/data/admin_transport.dart';
import 'package:admin_mobile/data/session_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences preferences;
  late SessionStore sessionStore;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    sessionStore = SessionStore(preferences);
  });

  test(
    'stores only the session cookie value and sends it on the next request',
    () async {
      const session = 'base64url-value=';
      final client = RecordingClient(<http.Response>[
        http.Response(
          '{"id":1}',
          200,
          headers: {'set-cookie': 'sessao=$session; HttpOnly; SameSite=Strict'},
        ),
        http.Response('[]', 200),
      ]);
      final transport = AdminTransport(
        client: client,
        sessionStore: sessionStore,
      );

      await transport.send(
        method: 'POST',
        path: '/api/login',
        body: {'email': 'admin@example.com', 'senha': 'senha'},
      );
      await transport.send(method: 'GET', path: '/api/admin/usuarios');

      expect(await sessionStore.read(), session);
      expect(client.requests.last.headers['cookie'], 'sessao=$session');
    },
  );

  test('clears the stored session after logout', () async {
    await sessionStore.write('current-session');
    final client = RecordingClient(<http.Response>[
      http.Response('{"ok":true}', 200),
    ]);
    final transport = AdminTransport(
      client: client,
      sessionStore: sessionStore,
    );

    await transport.send(method: 'POST', path: '/api/logout');

    expect(await sessionStore.read(), isNull);
  });

  test('clears the stored session when a request receives 401', () async {
    await sessionStore.write('expired-session');
    final client = RecordingClient(<http.Response>[
      http.Response('{"erro":"sessão expirada"}', 401),
    ]);
    final transport = AdminTransport(
      client: client,
      sessionStore: sessionStore,
    );

    await expectLater(
      transport.send(method: 'GET', path: '/api/admin/usuarios'),
      throwsA(
        isA<AdminTransportException>()
            .having((error) => error.statusCode, 'statusCode', 401)
            .having(
              (error) => error.category,
              'category',
              AdminErrorCategory.unauthenticated,
            ),
      ),
    );

    expect(await sessionStore.read(), isNull);
  });
}

class RecordingClient extends http.BaseClient {
  RecordingClient(this._responses);

  final List<http.Response> _responses;
  final List<http.BaseRequest> requests = <http.BaseRequest>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    final response = _responses.removeAt(0);
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(response.body)),
      response.statusCode,
      headers: response.headers,
    );
  }
}

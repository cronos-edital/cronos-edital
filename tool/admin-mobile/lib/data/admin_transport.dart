import 'dart:convert';

import 'package:http/http.dart' as http;

import 'admin_endpoint.dart';
import 'session_store.dart';

enum AdminErrorCategory { unauthenticated, forbidden, remote, network }

class AdminTransportException implements Exception {
  const AdminTransportException({
    required this.statusCode,
    required this.category,
  });

  final int? statusCode;
  final AdminErrorCategory category;
}

class AdminTransportResponse {
  const AdminTransportResponse({required this.statusCode, required this.body});

  final int statusCode;
  final Object? body;
}

abstract interface class AdminApiTransport {
  Future<AdminTransportResponse> send({
    required String method,
    required String path,
    Map<String, Object?>? body,
  });
}

class AdminTransport implements AdminApiTransport {
  AdminTransport({required this.client, required this.sessionStore});

  final http.Client client;
  final SessionStore sessionStore;

  @override
  Future<AdminTransportResponse> send({
    required String method,
    required String path,
    Map<String, Object?>? body,
  }) async {
    if (!path.startsWith('/') || path.startsWith('//')) {
      throw ArgumentError.value(path, 'path', 'O caminho da API é inválido.');
    }

    final request = http.Request(method, AdminEndpoint.canonical.resolve(path));
    request.headers['accept'] = 'application/json';
    if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final session = await sessionStore.read();
    if (session != null) {
      request.headers['cookie'] = 'sessao=$session';
    }

    http.Response response;
    try {
      response = await http.Response.fromStream(await client.send(request));
    } on Object {
      throw const AdminTransportException(
        statusCode: null,
        category: AdminErrorCategory.network,
      );
    }

    if (path == '/api/login' &&
        response.statusCode >= 200 &&
        response.statusCode < 300) {
      final sessionCookie = _sessionFromSetCookie(
        response.headers['set-cookie'],
      );
      if (sessionCookie != null) await sessionStore.write(sessionCookie);
    }
    if (path == '/api/logout' &&
        response.statusCode >= 200 &&
        response.statusCode < 300) {
      await sessionStore.clear();
    }
    if (response.statusCode == 401) {
      await sessionStore.clear();
      throw const AdminTransportException(
        statusCode: 401,
        category: AdminErrorCategory.unauthenticated,
      );
    }
    if (response.statusCode == 403) {
      throw const AdminTransportException(
        statusCode: 403,
        category: AdminErrorCategory.forbidden,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AdminTransportException(
        statusCode: response.statusCode,
        category: AdminErrorCategory.remote,
      );
    }

    return AdminTransportResponse(
      statusCode: response.statusCode,
      body: response.body.isEmpty ? null : jsonDecode(response.body),
    );
  }

  String? _sessionFromSetCookie(String? header) {
    if (header == null) return null;
    final cookie = header.split(';').first;
    final separator = cookie.indexOf('=');
    if (separator <= 0 || cookie.substring(0, separator).trim() != 'sessao') {
      return null;
    }
    final value = cookie.substring(separator + 1);
    return value.isEmpty ? null : value;
  }
}

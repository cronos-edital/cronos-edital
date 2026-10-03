import 'dart:convert';
import 'dart:io';

import 'package:ferramenta_gerar_licenca/banco_licencas.dart';
import 'package:ferramenta_gerar_licenca/licenca_generator.dart';

const _catalogoPremiumPadrao = 'https://cronos-editais.vercel.app/catalog.json';
const _maximoEditaisPremium = 500;

List<Map<String, Object?>>? _catalogoPremiumCache;
DateTime? _catalogoPremiumAtualizadoEm;

Future<void> main() async {
  final port = int.tryParse(Platform.environment['PORT'] ?? '') ?? 8787;
  final host = Platform.environment['HOST'] ?? '127.0.0.1';
  final chave = Platform.environment['LICENCA_CHAVE_PRIVADA']?.trim();
  final senhaAdmin = Platform.environment['ADMIN_SENHA']?.trim();
  if (port < 1 || port > 65535) {
    throw ArgumentError('PORT inválida.');
  }
  if (chave == null || chave.isEmpty) {
    throw StateError('LICENCA_CHAVE_PRIVADA não foi configurada.');
  }
  if (senhaAdmin == null || senhaAdmin.length < 8) {
    throw StateError('ADMIN_SENHA deve ter pelo menos 8 caracteres.');
  }

  final databaseUrl = Platform.environment['DATABASE_URL']?.trim();
  if (databaseUrl == null || databaseUrl.isEmpty) {
    throw StateError('DATABASE_URL não foi configurada.');
  }
  final banco = await BancoLicencas.conectar(databaseUrl: databaseUrl);
  await banco.garantirAdmin(
    email: Platform.environment['ADMIN_EMAIL'] ?? 'admin@localhost',
    senha: senhaAdmin,
  );
  final gerador = LicencaGenerator(chavePrivadaBase64: chave);
  final webRoot = Directory('${Directory.current.path}/web');
  final address = host == '0.0.0.0'
      ? InternetAddress.anyIPv4
      : InternetAddress.loopbackIPv4;
  final servidor = await HttpServer.bind(address, port);
  print('Painel de licenças: http://$host:${servidor.port}');
  await for (final request in servidor) {
    await _responder(request, banco, gerador, webRoot);
  }
}

Future<void> _responder(
  HttpRequest request,
  BancoLicencas banco,
  LicencaGenerator gerador,
  Directory webRoot,
) async {
  request.response.headers
    ..set('Cache-Control', 'no-store')
    ..set('X-Content-Type-Options', 'nosniff')
    ..set('Referrer-Policy', 'no-referrer')
    ..set(
      'Content-Security-Policy',
      "default-src 'self'; style-src 'self' https://fonts.googleapis.com; font-src https://fonts.gstatic.com; script-src 'self'; frame-ancestors 'none'",
    );
  try {
    if (request.method == 'POST' && request.uri.path == '/api/login') {
      final data = await _json(request);
      final usuario = await banco.autenticar(
        data['email'] as String? ?? '',
        data['senha'] as String? ?? '',
      );
      if (usuario == null) {
        return await _jsonResponse(request, 401, {
          'erro': 'E-mail ou senha inválidos.',
        });
      }
      final token = await banco.criarSessao(usuario['id'] as int);
      request.response.cookies.add(
        Cookie('sessao', token)
          ..httpOnly = true
          ..sameSite = SameSite.strict
          ..maxAge = 43200,
      );
      return await _jsonResponse(request, 200, usuario);
    }
    if (request.method == 'POST' && request.uri.path == '/api/logout') {
      await banco.encerrarSessao(_cookie(request, 'sessao'));
      request.response.cookies.add(
        Cookie('sessao', '')
          ..httpOnly = true
          ..maxAge = 0,
      );
      return await _jsonResponse(request, 200, {'ok': true});
    }
    if (request.method == 'GET' && request.uri.path == '/api/me') {
      return await _jsonResponse(
        request,
        200,
        await banco.usuarioDaSessao(_cookie(request, 'sessao')) ??
            {'autenticado': false},
      );
    }
    if (request.method == 'GET' && !request.uri.path.startsWith('/api/')) {
      return await _servirArquivo(request, webRoot);
    }

    final usuario = await banco.usuarioDaSessao(_cookie(request, 'sessao'));
    if (usuario == null) {
      return await _jsonResponse(request, 401, {
        'erro': 'Faça login para continuar.',
      });
    }
    final isAdmin = usuario['papel'] == 'ADMIN';
    if (request.method == 'GET' &&
        request.uri.path == '/api/admin/usuarios' &&
        isAdmin) {
      return await _jsonResponse(request, 200, await banco.listarUsuarios());
    }
    if (request.method == 'POST' &&
        request.uri.path == '/api/admin/usuarios' &&
        isAdmin) {
      final data = await _json(request);
      final plano = data['planoDias'] == null
          ? null
          : (data['planoDias'] as num).toInt();
      final criado = await banco.criarUsuario(
        nome: data['nome'] as String? ?? '',
        email: data['email'] as String? ?? '',
        senha: data['senha'] as String? ?? '',
        planoDias: plano,
      );
      return await _jsonResponse(request, 201, criado);
    }
    if (request.method == 'PATCH' &&
        request.uri.path.startsWith('/api/admin/usuarios/') &&
        isAdmin) {
      final id = int.parse(request.uri.path.split('/').last);
      final data = await _json(request);
      await banco.ativarUsuario(id, data['ativo'] == true);
      return await _jsonResponse(request, 200, {'ok': true});
    }
    if (request.method == 'POST' &&
        request.uri.path.startsWith('/api/admin/usuarios/') &&
        request.uri.path.endsWith('/liberar') &&
        isAdmin) {
      final parts = request.uri.path.split('/');
      final id = int.parse(parts[4]);
      final resultado = await banco.liberarDispositivo(
        usuarioId: id,
        gerar: (codigo, dias) => gerador
            .gerar(deviceCode: codigo, diasValidade: dias)
            .then((licenca) => licenca.toJson()),
      );
      return await _jsonResponse(request, 200, resultado);
    }
    if (request.method == 'GET' &&
        request.uri.path == '/api/minha-licenca' &&
        !isAdmin) {
      return await _jsonResponse(
        request,
        200,
        await banco.minhaLicenca(usuario['id'] as int) ?? {},
      );
    }
    if (request.method == 'POST' &&
        request.uri.path == '/api/minha-licenca' &&
        !isAdmin) {
      final data = await _json(request);
      final resultado = await banco.registrarDispositivo(
        usuarioId: usuario['id'] as int,
        deviceCode: data['deviceCode'] as String? ?? '',
      );
      return await _jsonResponse(request, 201, resultado);
    }
    if (request.method == 'GET' &&
        request.uri.path == '/api/meus-editais-premium' &&
        !isAdmin) {
      return await _jsonResponse(request, 200, await _listarEditaisPremium());
    }
    return await _jsonResponse(request, 403, {'erro': 'Acesso não permitido.'});
  } on FormatException catch (error) {
    return await _jsonResponse(request, 400, {'erro': error.message});
  } on ArgumentError catch (error) {
    return await _jsonResponse(request, 400, {
      'erro': error.message ?? 'Dados inválidos.',
    });
  } on StateError catch (error) {
    return await _jsonResponse(request, 409, {'erro': error.message});
  } on Object {
    return await _jsonResponse(request, 400, {
      'erro': 'Não foi possível processar a solicitação.',
    });
  }
}

Future<List<Map<String, Object?>>> _listarEditaisPremium() async {
  final agora = DateTime.now().toUtc();
  if (_catalogoPremiumCache != null &&
      _catalogoPremiumAtualizadoEm != null &&
      agora.difference(_catalogoPremiumAtualizadoEm!) <
          const Duration(minutes: 5)) {
    return _catalogoPremiumCache!;
  }

  final url =
      Platform.environment['PREMIUM_CATALOG_URL'] ?? _catalogoPremiumPadrao;
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'https') {
    throw StateError('PREMIUM_CATALOG_URL deve usar HTTPS.');
  }
  final cliente = HttpClient();
  try {
    final requisicao = await cliente
        .getUrl(uri)
        .timeout(const Duration(seconds: 10));
    final resposta = await requisicao.close().timeout(
      const Duration(seconds: 10),
    );
    if (resposta.statusCode != HttpStatus.ok) {
      throw StateError('Catálogo premium indisponível.');
    }
    final corpo = await utf8.decoder.bind(resposta).join();
    final raiz = jsonDecode(corpo);
    final payload = raiz is Map && raiz['payload'] is Map
        ? raiz['payload'] as Map
        : raiz;
    final editais = payload is Map ? payload['editais'] : null;
    if (editais is! List || editais.length > _maximoEditaisPremium) {
      throw StateError('Catálogo premium inválido.');
    }
    final itens = editais
        .whereType<Map>()
        .map((edital) {
          String texto(String campo) => (edital[campo] ?? '').toString().trim();
          // O catálogo legado ainda carrega resíduos de parsing: linhas de
          // régua, rótulo da ficha informativa e "A definir". Removemos na
          // borda, sem alterar o catálogo publicado.
          String limpo(String valor) {
            if (valor.contains('FICHA INFORMATIVA')) return '';
            if (valor.contains('====')) return '';
            if (valor.toLowerCase() == 'a definir') return '';
            return valor;
          }

          final titulo = limpo(texto('titulo'));
          final orgao = limpo(texto('orgao'));
          return <String, Object?>{
            'id': texto('id'),
            'titulo': titulo.isNotEmpty
                ? titulo
                : (orgao.isNotEmpty ? orgao : texto('id')),
            'cargo': limpo(texto('cargo')),
            'orgao': orgao,
            'banca': limpo(texto('banca')),
            'ano': texto('ano'),
          };
        })
        .where((edital) => (edital['id'] as String).isNotEmpty)
        .toList();
    _catalogoPremiumCache = itens;
    _catalogoPremiumAtualizadoEm = agora;
    return itens;
  } finally {
    cliente.close(force: true);
  }
}

Future<Map<String, dynamic>> _json(HttpRequest request) async {
  if (request.headers.contentType?.mimeType != 'application/json') {
    throw const FormatException('Content-Type inválido.');
  }
  if (request.contentLength > 4096) {
    throw const FormatException('Corpo muito grande.');
  }
  final value = jsonDecode(await utf8.decoder.bind(request).join());
  if (value is! Map<String, dynamic>) {
    throw const FormatException('JSON inválido.');
  }
  return value;
}

Future<void> _jsonResponse(HttpRequest request, int status, Object data) async {
  request.response.statusCode = status;
  request.response.headers.contentType = ContentType.json;
  request.response.write(jsonEncode(data));
  await request.response.close();
}

String? _cookie(HttpRequest request, String nome) {
  for (final cookie in request.cookies) {
    if (cookie.name == nome) {
      return cookie.value;
    }
  }
  return null;
}

Future<void> _servirArquivo(HttpRequest request, Directory webRoot) async {
  final path = request.uri.path == '/' ? '/index.html' : request.uri.path;
  final rootPath = webRoot.resolveSymbolicLinksSync();
  final file = File('${webRoot.path}$path');
  if (!await file.exists()) {
    return await _jsonResponse(request, 404, {
      'erro': 'Página não encontrada.',
    });
  }
  final filePath = file.resolveSymbolicLinksSync();
  if (!filePath.startsWith('$rootPath${Platform.pathSeparator}')) {
    return await _jsonResponse(request, 404, {
      'erro': 'Página não encontrada.',
    });
  }
  request.response.headers.contentType = ContentType.parse(_contentType(path));
  await request.response.addStream(file.openRead());
  await request.response.close();
}

String _contentType(String path) => switch (path.split('.').last) {
  'css' => 'text/css; charset=utf-8',
  'js' => 'application/javascript; charset=utf-8',
  _ => 'text/html; charset=utf-8',
};

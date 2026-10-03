import 'dart:convert';
import 'dart:io';

import 'package:ferramenta_gerar_licenca/banco_licencas.dart';
import 'package:ferramenta_gerar_licenca/catalogo_premium.dart';
import 'package:ferramenta_gerar_licenca/configuracao_servico.dart';
import 'package:ferramenta_gerar_licenca/licenca_generator.dart';
import 'package:ferramenta_gerar_licenca/politica_rotas.dart';

final _catalogoPremiumCache = _CatalogoPremiumCache();

/// Catálogo publicado pelo repositório oficial, com cache curto.
class _CatalogoPremiumCache {
  Map<String, dynamic>? _catalogo;
  DateTime? _atualizadoEm;

  Uri get _origem => Uri.parse(
    Platform.environment['PREMIUM_CATALOG_URL'] ??
        'https://$kHostOrigemPremium${kCaminhoOrigemPremium}catalog.json',
  );

  Future<Map<String, dynamic>> obter({bool forcar = false}) async {
    final agora = DateTime.now().toUtc();
    if (!forcar &&
        _catalogo != null &&
        _atualizadoEm != null &&
        agora.difference(_atualizadoEm!) < const Duration(minutes: 5)) {
      return _catalogo!;
    }
    final catalogo = await catalogoPremiumBuscar(_origem);
    catalogoPremiumPayload(catalogo);
    _catalogo = catalogo;
    _atualizadoEm = agora;
    return catalogo;
  }
}

Future<void> main() async {
  final configuracao = ServiceConfiguration.fromEnvironment(
    Platform.environment,
  );
  final port = int.tryParse(Platform.environment['PORT'] ?? '') ?? 8787;
  final host = Platform.environment['HOST'] ?? '127.0.0.1';
  if (port < 1 || port > 65535) {
    throw ArgumentError('PORT inválida.');
  }

  final banco = await BancoLicencas.conectar(
    databaseUrl: configuracao.databaseUrl,
  );
  if (configuracao.mode != ServiceMode.public) {
    await banco.garantirAdmin(
      email: configuracao.adminEmail!,
      senha: configuracao.adminPassword!,
    );
  }
  final gerador = configuracao.mode != ServiceMode.public
      ? LicencaGenerator(
          chavePrivadaBase64: configuracao.requireAdminSigningKey(),
        )
      : null;
  final webRoot = Directory('${Directory.current.path}/web');
  final address = host == '0.0.0.0'
      ? InternetAddress.anyIPv4
      : InternetAddress.loopbackIPv4;
  final servidor = await HttpServer.bind(address, port);
  print('Painel de licenças: http://$host:${servidor.port}');
  await for (final request in servidor) {
    await _responder(request, banco, gerador, configuracao, webRoot);
  }
}

Future<void> _responder(
  HttpRequest request,
  BancoLicencas banco,
  LicencaGenerator? gerador,
  ServiceConfiguration configuracao,
  Directory webRoot,
) async {
  request.response.headers
    ..set('Cache-Control', 'no-store')
    ..set('X-Content-Type-Options', 'nosniff')
    ..set('Referrer-Policy', 'no-referrer')
    ..set(
      'Content-Security-Policy',
      "default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; frame-ancestors 'none'",
    );
  try {
    final access = routeAccessFor(
      configuracao.mode,
      request.method,
      request.uri.path,
    );
    if (access.isDenied) {
      return await _jsonResponse(request, 403, {
        'erro': 'Acesso não permitido.',
      });
    }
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
      if (!acceptsLoginRole(configuracao.mode, usuario['papel']! as String)) {
        return await _jsonResponse(request, 403, {
          'erro': 'Acesso não permitido.',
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
    if (access.isPublicResource) {
      if (request.uri.path == '/catalog.json') {
        return await _servirCatalogo(request);
      }
      if (!request.uri.path.startsWith('/api/')) {
        if (_eEditalPremium(request.uri.path)) {
          return await _servirEditalPremium(request);
        }
        return await _servirArquivo(request, webRoot);
      }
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
    if (!access.requiresSession ||
        !access.allowsRole(usuario['papel']! as String)) {
      return await _jsonResponse(request, 403, {
        'erro': 'Acesso não permitido.',
      });
    }
    if (request.method == 'GET' && request.uri.path == '/api/admin/usuarios') {
      return await _jsonResponse(request, 200, await banco.listarUsuarios());
    }
    if (request.method == 'POST' && request.uri.path == '/api/admin/usuarios') {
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
        request.uri.path.startsWith('/api/admin/usuarios/')) {
      final id = int.parse(request.uri.path.split('/').last);
      final data = await _json(request);
      await banco.ativarUsuario(id, data['ativo'] == true);
      return await _jsonResponse(request, 200, {'ok': true});
    }
    if (request.method == 'POST' &&
        request.uri.path.startsWith('/api/admin/usuarios/') &&
        request.uri.path.endsWith('/liberar')) {
      final parts = request.uri.path.split('/');
      final id = int.parse(parts[4]);
      final resultado = await banco.liberarDispositivo(
        usuarioId: id,
        gerar: (codigo, dias) => gerador!
            .gerar(deviceCode: codigo, diasValidade: dias)
            .then((licenca) => licenca.toJson()),
      );
      return await _jsonResponse(request, 200, resultado);
    }
    if (request.method == 'GET' && request.uri.path == '/api/minha-licenca') {
      return await _jsonResponse(
        request,
        200,
        await banco.minhaLicenca(usuario['id'] as int) ?? {},
      );
    }
    if (request.method == 'POST' && request.uri.path == '/api/minha-licenca') {
      final data = await _json(request);
      final resultado = await banco.registrarDispositivo(
        usuarioId: usuario['id'] as int,
        deviceCode: data['deviceCode'] as String? ?? '',
      );
      return await _jsonResponse(request, 201, resultado);
    }
    if (request.method == 'GET' &&
        request.uri.path == '/api/meus-editais-premium') {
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
  final catalogo = await _catalogoPremiumCache.obter();
  final editais = catalogoPremiumPayload(catalogo)['editais']! as List;
  return editais
      .whereType<Map>()
      .map((edital) => catalogoPremiumResumo(Map<String, dynamic>.from(edital)))
      .where((edital) => (edital['id'] as String).isNotEmpty)
      .toList();
}

/// `true` quando o caminho é um arquivo de edital premium.
bool _eEditalPremium(String caminho) {
  // O catálogo mantém `arquivo` e `imagem` como caminhos relativos, para que a
  // assinatura continue válida. O aplicativo resolve esses caminhos contra a
  // URL do catálogo, então qualquer arquivo com extensão permitida é
  // encaminhado para a origem oficial.
  if (_arquivosDoPainel.contains(caminho) || _eAssetDoPainel(caminho)) {
    return false;
  }
  try {
    catalogoPremiumCaminhoSeguro(caminho.substring(1));
    return true;
  } on FormatException {
    return false;
  }
}

const Set<String> _arquivosDoPainel = {
  '/',
  '/index.html',
  '/app.js',
  '/styles.css',
  '/favicon.ico',
};

/// `true` quando o caminho pertence aos assets locais do painel, inclusive os
/// arquivos vendorizados de Bootstrap e AdminLTE. Esses caminhos precisam ser
/// servidos a partir de `web/`, nunca encaminhados ao repositório de editais.
bool _eAssetDoPainel(String caminho) => caminho.startsWith('/vendor/');

/// Catálogo público para o aplicativo, servido sem autenticação.
Future<void> _servirCatalogo(HttpRequest request) async {
  final catalogo = await _catalogoPremiumCache.obter();
  catalogoPremiumPayload(catalogo);
  request.response.headers
    ..set('Content-Type', 'application/json; charset=utf-8')
    ..set('Cache-Control', 'public, max-age=300')
    ..set('Access-Control-Allow-Origin', '*');
  request.response.write(jsonEncode(catalogo));
  await request.response.close();
}

/// Encaminha um arquivo de edital do repositório oficial.
Future<void> _servirEditalPremium(HttpRequest request) async {
  final caminhoCru = request.uri.path.substring(1);
  final seguro = catalogoPremiumCaminhoSeguro(caminhoCru);
  // O caminho ainda está codificado: `catalogoPremiumUriOrigem` decodifica uma
  // única vez. Passar o caminho já decodificado tentaria decodificar duas vezes.
  final origem = catalogoPremiumUriOrigem(caminhoCru);
  final cliente = HttpClient();
  try {
    final requisicao = await cliente
        .getUrl(origem)
        .timeout(const Duration(seconds: 20));
    final resposta = await requisicao.close().timeout(
      const Duration(seconds: 20),
    );
    if (resposta.statusCode != HttpStatus.ok) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    request.response.headers
      ..set('Content-Type', catalogoPremiumContentType(seguro.extensao))
      ..set('Cache-Control', 'public, max-age=3600')
      ..set('Access-Control-Allow-Origin', '*');
    await request.response.addStream(resposta);
    await request.response.close();
  } on SocketException {
    request.response.statusCode = HttpStatus.badGateway;
    await request.response.close();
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

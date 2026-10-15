import 'dart:convert';
import 'dart:io';

import 'package:ferramenta_gerar_licenca/banco_licencas.dart';
import 'package:ferramenta_gerar_licenca/catalogo_premium.dart';
import 'package:ferramenta_gerar_licenca/configuracao_servico.dart';
import 'package:ferramenta_gerar_licenca/configuracoes_site.dart';
import 'package:ferramenta_gerar_licenca/editais.dart';
import 'package:ferramenta_gerar_licenca/licenca_generator.dart';
import 'package:ferramenta_gerar_licenca/notificacoes_editais_api.dart';
import 'package:ferramenta_gerar_licenca/politica_rotas.dart';
import 'package:ferramenta_gerar_licenca/registro_dispositivo.dart';

/// Origens autorizadas a enviar cadastros via `POST /api/leads`. A landing
/// page pública é um projeto Vercel separado deste painel.
const Set<String> _origensLeadsPermitidas = {
  'https://cronos-edital.vercel.app',
};

final _emailValido = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// Editais Premium gratuitos por mês no plano Free, por dispositivo.
const int _limitePremiumGratuitoMensal = 3;

/// `AAAA-MM` em UTC -- usado como chave de "mês" pra zerar a cota.
String _mesReferenciaAtual() {
  final agora = DateTime.now().toUtc();
  return '${agora.year}-${agora.month.toString().padLeft(2, '0')}';
}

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
    if (request.method == 'OPTIONS' && request.uri.path == '/api/leads') {
      return await _cors(request);
    }
    if (request.method == 'OPTIONS' &&
        request.uri.path == '/api/premium/cota') {
      return await _cors(request);
    }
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
    if (request.method == 'POST' && request.uri.path == '/api/leads') {
      _setCorsHeader(request);
      final data = await _json(request);
      final nome = (data['nome'] as String? ?? '').trim();
      final email = (data['email'] as String? ?? '').trim();
      final whatsapp = (data['whatsapp'] as String? ?? '').trim();
      final origem = (data['origem'] as String? ?? '').trim();
      if (nome.isEmpty || nome.length > 120) {
        throw const FormatException('Informe o nome.');
      }
      if (!_emailValido.hasMatch(email) || email.length > 160) {
        throw const FormatException('Informe um e-mail válido.');
      }
      final digitos = whatsapp.replaceAll(RegExp(r'[^0-9]'), '');
      if (digitos.length < 10 || digitos.length > 13) {
        throw const FormatException('Informe um WhatsApp válido.');
      }
      await banco.criarLead(
        nome: nome,
        email: email,
        whatsapp: whatsapp,
        origem: origem.length > 80 ? origem.substring(0, 80) : origem,
      );
      return await _jsonResponse(request, 201, {'ok': true});
    }
    if (request.method == 'GET' &&
        request.uri.path == '/api/editais-premium-gratis') {
      _setCorsHeader(request);
      return await _jsonResponse(
        request,
        200,
        await _listarEditaisPremium(banco),
      );
    }
    if (request.method == 'GET' && request.uri.path == '/api/premium/cota') {
      _setCorsHeader(request);
      final deviceCode = (request.uri.queryParameters['deviceCode'] ?? '')
          .trim();
      if (deviceCode.isEmpty) {
        throw const FormatException('Informe o deviceCode.');
      }
      final mes = _mesReferenciaAtual();
      final usados = await banco.contarUsoPremiumGratuito(
        deviceCode: deviceCode,
        mesReferencia: mes,
      );
      return await _jsonResponse(request, 200, {
        'mes': mes,
        'usados': usados,
        'limite': _limitePremiumGratuitoMensal,
        'restantes': (_limitePremiumGratuitoMensal - usados).clamp(
          0,
          _limitePremiumGratuitoMensal,
        ),
      });
    }
    if (request.method == 'POST' && request.uri.path == '/api/premium/cota') {
      _setCorsHeader(request);
      final data = await _json(request);
      final deviceCode = (data['deviceCode'] as String? ?? '').trim();
      final editalId = (data['editalId'] as String? ?? '').trim();
      if (deviceCode.isEmpty || editalId.isEmpty) {
        throw const FormatException('Informe deviceCode e editalId.');
      }
      final mes = _mesReferenciaAtual();
      final permitido = await banco.registrarUsoPremiumGratuito(
        deviceCode: deviceCode,
        editalId: editalId,
        mesReferencia: mes,
        limiteMensal: _limitePremiumGratuitoMensal,
      );
      final usados = await banco.contarUsoPremiumGratuito(
        deviceCode: deviceCode,
        mesReferencia: mes,
      );
      return await _jsonResponse(request, permitido ? 200 : 403, {
        'permitido': permitido,
        'mes': mes,
        'usados': usados,
        'restantes': (_limitePremiumGratuitoMensal - usados).clamp(
          0,
          _limitePremiumGratuitoMensal,
        ),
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
      // A duração da sessão vem da configuração do site.
      final configuracoes = ConfiguracoesSite.fromMap(
        await banco.lerConfiguracoesSite(),
      );
      final token = await banco.criarSessao(
        usuario['id'] as int,
        duracaoHoras: configuracoes.tempoSessaoHoras,
      );
      request.response.cookies.add(
        Cookie('sessao', token)
          ..httpOnly = true
          ..sameSite = SameSite.strict
          ..maxAge = configuracoes.tempoSessaoHoras * 3600,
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
    if (access.isDeviceNotificationEndpoint) {
      final licenseToken = _bearerToken(request);
      final deviceCode = request.headers.value('X-Device-Code');
      if (licenseToken == null || deviceCode == null || deviceCode.isEmpty) {
        return await _jsonResponse(request, 401, {
          'erro': 'Dispositivo não autorizado.',
        });
      }
      // A fila responde por conta própria: um par de credenciais recusado é
      // 401 e nunca carrega a mensagem interna do banco.
      try {
        if (request.method == 'GET') {
          return await _jsonResponse(
            request,
            200,
            await banco.caixaDeNotificacoes(
              deviceCode: deviceCode,
              licenseToken: licenseToken,
            ),
          );
        }
        final notificationId = int.parse(request.uri.path.split('/')[4]);
        return await _jsonResponse(
          request,
          200,
          await banco.marcarNotificacaoComoLida(
            notificationId: notificationId,
            deviceCode: deviceCode,
            licenseToken: licenseToken,
          ),
        );
      } on Object catch (erro) {
        final falha = respostaDeFalhaDeDispositivo(erro);
        return await _jsonResponse(
          request,
          falha.statusCode,
          jsonDecode(falha.corpo) as Map<String, Object?>,
        );
      }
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
    if (request.method == 'POST' &&
        RegExp(
          r'^/api/admin/usuarios/[0-9]+/notificacoes-editais$',
        ).hasMatch(request.uri.path)) {
      final usuarioId = int.parse(request.uri.path.split('/')[4]);
      final dados = await _json(request);
      final editalId = dados['editalId'];
      if (editalId is! String || !RegExp(r'^[a-z0-9-]+$').hasMatch(editalId)) {
        throw const FormatException('editalId inválido.');
      }
      final editais = await _listarEditaisPremium(banco);
      final edital = editais
          .where((item) => item['id'] == editalId)
          .firstOrNull;
      if (edital == null) throw const FormatException('Edital não encontrado.');
      final criada = await banco.criarNotificacaoEdital(
        usuarioId: usuarioId,
        editalId: editalId,
        titulo: edital['titulo']! as String,
        orgao: edital['orgao']! as String,
      );
      return await _jsonResponse(request, 201, criada);
    }
    if (request.uri.path == '/api/admin/configuracoes') {
      if (request.method == 'GET') {
        final configuracoes = ConfiguracoesSite.fromMap(
          await banco.lerConfiguracoesSite(),
        );
        return await _jsonResponse(
          request,
          200,
          _configuracoesJson(configuracoes),
        );
      }
      if (request.method == 'PUT') {
        final dados = await _json(request);
        // Validar antes de gravar evita deixar a tabela com meia configuração.
        final atualizadas = <String, Object?>{
          ...await banco.lerConfiguracoesSite(),
          ..._configuracoesAceitas(dados),
        };
        final configuracoes = ConfiguracoesSite.fromMap(atualizadas);
        await banco.gravarConfiguracoesSite(configuracoes.paraMapa());
        return await _jsonResponse(
          request,
          200,
          _configuracoesJson(configuracoes),
        );
      }
    }
    if (request.uri.path == '/api/admin/editais') {
      if (request.method == 'GET') {
        return await _jsonResponse(
          request,
          200,
          (await banco.listarEditais())
              .map(EditalRegistro.fromMapa)
              .map((edital) => edital.paraJson())
              .toList(),
        );
      }
      if (request.method == 'POST') {
        final dados = await _json(request);
        final registro = EditalRegistro.fromMapa(dados);
        final salvo = await banco.salvarEdital(
          _editalParaGravacao(registro),
          id: registro.id,
          criadoEm: registro.criadoEm ?? DateTime.now().toUtc(),
        );
        return await _jsonResponse(request, 201, salvo);
      }
    }
    if (request.method == 'DELETE' &&
        request.uri.path.startsWith('/api/admin/editais/')) {
      final id = Uri.decodeComponent(request.uri.path.split('/').last);
      await banco.excluirEdital(id);
      return await _jsonResponse(request, 200, {'ok': true});
    }
    if (request.method == 'PUT' &&
        request.uri.path.startsWith('/api/admin/editais/')) {
      // Edição completa de um edital já cadastrado. Preserva o id original
      // (passado na URL) mesmo que o título mude -- sem isso, o id seria
      // recalculado a partir do novo título e a edição criaria um
      // registro duplicado em vez de atualizar o existente.
      final id = Uri.decodeComponent(request.uri.path.split('/').last);
      final dados = await _json(request);
      final registro = EditalRegistro.fromMapa(dados, idExistente: id);
      final salvo = await banco.salvarEdital(
        _editalParaGravacao(registro),
        id: registro.id,
        criadoEm: registro.criadoEm ?? DateTime.now().toUtc(),
      );
      return await _jsonResponse(request, 200, salvo);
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
    if (request.method == 'PUT' &&
        RegExp(r'^/api/admin/usuarios/[0-9]+$').hasMatch(request.uri.path)) {
      final id = int.parse(request.uri.path.split('/').last);
      final data = await _json(request);
      final plano = data['planoDias'] == null
          ? null
          : (data['planoDias'] as num).toInt();
      final atualizado = await banco.atualizarUsuario(
        id,
        nome: data['nome'] as String?,
        email: data['email'] as String?,
        senha: data['senha'] as String?,
        planoDias: plano,
        ativo: data['ativo'] is bool ? data['ativo'] as bool : null,
      );
      return await _jsonResponse(request, 200, atualizado);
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
      final resposta = respostaDeRegistroDispositivo(resultado);
      return await _jsonResponse(
        request,
        resposta.statusCode,
        jsonDecode(resposta.corpo) as Map<String, Object?>,
      );
    }
    if (request.method == 'GET' &&
        request.uri.path == '/api/meus-editais-premium') {
      return await _jsonResponse(
        request,
        200,
        await _listarEditaisPremium(banco),
      );
    }
    if (request.method == 'GET' && request.uri.path == '/api/admin/leads') {
      return await _jsonResponse(request, 200, await banco.listarLeads());
    }
    if (request.method == 'GET' && request.uri.path == '/api/admin/leads.csv') {
      return await _csvResponse(request, await banco.listarLeads());
    }
    if (request.method == 'GET' &&
        request.uri.path == '/api/admin/editais-candidatos') {
      return await _jsonResponse(
        request,
        200,
        await banco.listarCandidatosEdital(),
      );
    }
    if (request.method == 'GET' &&
        request.uri.path == '/api/admin/editais-candidatos/estatisticas') {
      return await _jsonResponse(
        request,
        200,
        await banco.estatisticasCandidatosEdital(),
      );
    }
    final acaoCandidato = _acaoCandidatoId(request.uri.path);
    if (request.method == 'POST' && acaoCandidato != null) {
      final (id, acao) = acaoCandidato;
      if (acao == 'rejeitar') {
        await banco.rejeitarCandidatoEdital(id);
        return await _jsonResponse(request, 200, {'ok': true});
      }
      final data = await _json(request);
      final titulo = (data['titulo'] as String? ?? '').trim();
      final orgao = (data['orgao'] as String? ?? '').trim();
      if (titulo.isEmpty) {
        throw const FormatException('Informe o título do edital.');
      }
      final edital = await banco.aprovarCandidatoEdital(
        id,
        tituloFinal: titulo,
        orgao: orgao,
      );
      return await _jsonResponse(request, 200, edital);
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

Future<List<Map<String, Object?>>> _listarEditaisPremium(
  BancoLicencas banco,
) async {
  final catalogo = await _catalogoPremiumCache.obter();
  final editais = catalogoPremiumPayload(catalogo)['editais']! as List;
  final doCatalogoExterno = editais
      .whereType<Map>()
      .map((edital) => catalogoPremiumResumo(Map<String, dynamic>.from(edital)))
      .where((edital) => (edital['id'] as String).isNotEmpty);

  // Editais aprovados pela fila de revisão (buscador automático) ficam na
  // nossa tabela, não no catálogo externo -- sem isso, aprovar um candidato
  // nunca aparecia pra ninguém.
  final idsDoCatalogoExterno = doCatalogoExterno
      .map((edital) => edital['id'] as String)
      .toSet();
  final locaisPremium = (await banco.listarEditais(somentePremium: true))
      .map(EditalRegistro.fromMapa)
      .map((edital) => edital.paraResumo())
      .where((edital) => !idsDoCatalogoExterno.contains(edital['id']));

  return <Map<String, Object?>>[...doCatalogoExterno, ...locaisPremium];
}

/// Resposta da API de configurações, com nomes em camelCase.
Map<String, Object?> _configuracoesJson(ConfiguracoesSite configuracoes) => {
  'nomeSite': configuracoes.nomeSite,
  'descricao': configuracoes.descricao,
  'contatoEmail': configuracoes.contatoEmail,
  'whatsapp': configuracoes.whatsapp,
  'rodape': configuracoes.rodape,
  'aviso': configuracoes.aviso,
  'catalogoUrl': configuracoes.catalogoUrl,
  'planosAtivos': configuracoes.planosAtivos,
  'diasPadraoPlano': configuracoes.diasPadraoPlano,
  'tempoSessaoHoras': configuracoes.tempoSessaoHoras,
  'liberacaoAutomatica': configuracoes.liberacaoAutomatica,
  'manutencao': configuracoes.manutencao,
  'permitirAutoCadastro': configuracoes.permitirAutoCadastro,
};

/// Aceita do corpo da requisição apenas chaves conhecidas, convertendo o
/// nome da API para o nome da coluna. Uma chave desconhecida é erro, para que
/// o painel não acredite ter salvo algo que o servidor descartou.
Map<String, Object?> _configuracoesAceitas(Map<String, dynamic> dados) {
  const paraColuna = <String, String>{
    'nomeSite': 'nome_site',
    'descricao': 'descricao',
    'contatoEmail': 'contato_email',
    'whatsapp': 'whatsapp',
    'rodape': 'rodape',
    'aviso': 'aviso',
    'catalogoUrl': 'catalogo_url',
    'planosAtivos': 'planos_ativos',
    'diasPadraoPlano': 'dias_padrao_plano',
    'tempoSessaoHoras': 'tempo_sessao_horas',
    'liberacaoAutomatica': 'liberacao_automatica',
    'manutencao': 'manutencao',
    'permitirAutoCadastro': 'permitir_auto_cadastro',
  };
  final aceitas = <String, Object?>{};
  for (final entrada in dados.entries) {
    final coluna = paraColuna[entrada.key];
    if (coluna == null) {
      throw ArgumentError('Configuração desconhecida: ${entrada.key}.');
    }
    final valor = entrada.value;
    aceitas[coluna] = switch (valor) {
      // `null` é o plano vitalício e precisa de token próprio. String vazia
      // significaria "volte ao padrão", o que apagaria a escolha.
      null when coluna == 'dias_padrao_plano' => kTokenVitalicio,
      null => '',
      final bool v => v ? 'true' : 'false',
      final List<Object?> v =>
        v
            .map((item) => item == null ? kTokenVitalicio : item.toString())
            .join(','),
      _ => valor.toString(),
    };
  }
  return aceitas;
}

/// Colunas aceitas por `salvarEdital`, com os tipos já normalizados.
Map<String, Object?> _editalParaGravacao(EditalRegistro edital) => {
  'titulo': edital.titulo,
  'orgao': edital.orgao,
  'banca': edital.banca,
  'cargo': edital.cargo,
  'ano': edital.ano,
  'descricao': edital.descricao,
  'pasta': edital.pasta,
  'arquivo': edital.arquivoRelativo,
  'imagem': edital.imagemRelativa,
  'premium': edital.premium,
  'salario': edital.salario,
  'materias': edital.materias,
};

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

String? _bearerToken(HttpRequest request) {
  final authorization = request.headers.value(HttpHeaders.authorizationHeader);
  if (authorization == null || !authorization.startsWith('Bearer ')) {
    return null;
  }
  final token = authorization.substring('Bearer '.length).trim();
  return token.isEmpty ? null : token;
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

/// Extrai `(id, aprovar|rejeitar)` de
/// `/api/admin/editais-candidatos/<id>/<acao>`, ou `null` se o caminho não
/// casar com esse padrão.
(int, String)? _acaoCandidatoId(String path) {
  final match = RegExp(
    r'^/api/admin/editais-candidatos/([0-9]+)/(aprovar|rejeitar)$',
  ).firstMatch(path);
  if (match == null) return null;
  return (int.parse(match.group(1)!), match.group(2)!);
}

/// Responde ao preflight CORS de `/api/leads`. Só a origem conhecida da
/// landing page recebe o cabeçalho; qualquer outra origem é ignorada e o
/// navegador bloqueia a chamada por conta própria.
Future<void> _cors(HttpRequest request) async {
  _setCorsHeader(request);
  request.response.headers.set('Access-Control-Allow-Methods', 'POST');
  request.response.headers.set('Access-Control-Allow-Headers', 'Content-Type');
  request.response.statusCode = 204;
  await request.response.close();
}

void _setCorsHeader(HttpRequest request) {
  final origem = request.headers.value('Origin');
  if (origem != null && _origensLeadsPermitidas.contains(origem)) {
    request.response.headers.set('Access-Control-Allow-Origin', origem);
  }
}

/// CSV simples para exportação manual pelo admin. Cada campo é escapado com
/// aspas duplas para proteger contra vírgulas e quebras de linha no nome.
Future<void> _csvResponse(
  HttpRequest request,
  List<Map<String, Object?>> linhas,
) async {
  final buffer = StringBuffer('nome,email,whatsapp,origem,criado_em\n');
  for (final linha in linhas) {
    buffer.writeln(
      [
        linha['nome'],
        linha['email'],
        linha['whatsapp'],
        linha['origem'],
        linha['criado_em'],
      ].map(_csvCampo).join(','),
    );
  }
  request.response.headers
    ..set('Content-Type', 'text/csv; charset=utf-8')
    ..set('Content-Disposition', 'attachment; filename="leads-marketing.csv"');
  request.response.write(buffer.toString());
  await request.response.close();
}

String _csvCampo(Object? valor) =>
    '"${(valor ?? '').toString().replaceAll('"', '""')}"';

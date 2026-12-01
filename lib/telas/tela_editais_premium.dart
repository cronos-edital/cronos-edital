import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../db/app_storage.dart';
import '../db/database_helper.dart';
import '../servicos/limpeza_duplicados_service.dart';
import '../servicos/catalogo_premium_security.dart';
import '../servicos/premium_download.dart';
import '../servicos/offline_license.dart';
import '../servicos/materiais_premium_service.dart';
import '../servicos/premium_gate.dart';
import 'tela_materiais.dart';
import '../widgets/paywall_sheet.dart';
import '../log_utils.dart';
import 'tela_login_assinante.dart';

/// Base do painel único que também recebe as rotas de cota Premium
/// gratuita (plano Free, 3 editais/mês por dispositivo).
const String _kPainelBaseUrl = 'https://api.tapiocageek.com.br';

/// Catálogo servido pelo painel único do Cronos Edital. Os caminhos
/// `arquivo` e `imagem` são relativos a esta URL e encaminhados pelo painel
/// para o repositório oficial de distribuição.
const String _kCatalogUrl = 'https://api.tapiocageek.com.br/catalog.json';

// Chaves usadas para cache local (offline-first)
const String _kChaveCacheCatalogo = 'premium_catalogo_cache';
const String _kPrefixoCacheEdital = 'premium_edital_';
const String _kPrefixoMetadataEdital = 'premium_metadata_';

/// URI de requisição do catálogo premium. Deliberadamente sem parâmetro de
/// cache-busting (`?t=...`): a URL estável preserva o cache HTTP configurado
/// pela HostGator para `catalog.json` (issue #25).
Uri uriCatalogoPremium() => Uri.parse(_kCatalogUrl);

/// URI de requisição de um arquivo de edital premium. Deliberadamente sem
/// parâmetro de cache-busting (issue #25): o arquivo é versionado pelo
/// próprio catálogo, e um `?t=<timestamp>` aqui anularia o cache do CDN do
/// jeito que anulava no `catalog.json`.
Uri uriDownloadPremium(String url) => Uri.parse(url);

/// Largura em pixels físicos para decodificar a capa exibida com 56 dp.
int larguraDecodificacaoCapa(double devicePixelRatio) =>
    (56 * devicePixelRatio).ceil();

String normalizarUrlPremium(String? valor, {String baseUrl = _kCatalogUrl}) {
  final raw = (valor ?? '').trim();
  if (raw.isEmpty) return '';

  final normalizado = raw.replaceAll('\\', '/');
  if (normalizado.startsWith('//')) {
    return 'https:$normalizado';
  }
  if (normalizado.startsWith('http://')) {
    return normalizado.replaceFirst('http://', 'https://');
  }
  if (normalizado.startsWith('https://')) {
    return normalizado;
  }

  try {
    return Uri.parse(baseUrl).resolve(normalizado).toString();
  } catch (e) {
    // URL relativa que não resolve contra baseUrl (formato inesperado do
    // catálogo): devolve como veio — a chamada HTTP adiante é quem vai
    // efetivamente falhar e mostrar erro ao usuário, se for o caso.
    logErroTratado('normalizarUrlPremium', e);
    return normalizado;
  }
}

class TelaEditaisPremium extends StatefulWidget {
  const TelaEditaisPremium({super.key, this.buscaInicial});

  final String? buscaInicial;

  @override
  State<TelaEditaisPremium> createState() => _TelaEditaisPremiumState();
}

class _TelaEditaisPremiumState extends State<TelaEditaisPremium> {
  bool _carregando = true;
  String? _erro;
  bool _offline =
      false; // true quando estamos mostrando dados de cache sem confirmação do servidor
  List<Map<String, dynamic>> _itens = [];
  Set<String> _instalados = {};
  String _busca = '';
  String? _instalandoId;

  // Cota Premium gratuita (plano Free, 3 editais/mês por dispositivo).
  // null enquanto não carregou; só é consultada pra quem não é assinante.
  int? _cotaRestante;
  int _cotaLimite = 3;

  @override
  void initState() {
    super.initState();
    _busca = widget.buscaInicial ?? '';
    _iniciar();
  }

  Future<void> _iniciar() async {
    final cronometroTotal = Stopwatch()..start();
    // A limpeza de concursos duplicados é uma migração pontual de uso único
    // (a flag interna do serviço garante isso) e não deve atrasar a
    // primeira renderização da lista (issue #23). Roda em paralelo: o aviso
    // de remoção, se houver, chega depois que o catálogo já está na tela.
    unawaited(_executarLimpezaDuplicados());
    if (!PremiumGate.instance.currentValue) {
      unawaited(_atualizarCotaGratuita());
    }
    await _carregarCatalogo();
    cronometroTotal.stop();
    logTempo(
      'TelaEditaisPremium._iniciar (até primeira pintura)',
      cronometroTotal.elapsed,
    );
  }

  /// Consulta quanto da cota Premium gratuita do mês este dispositivo já
  /// usou. Só chamada pra quem não é assinante -- assinante não tem cota.
  Future<void> _atualizarCotaGratuita() async {
    try {
      final deviceCode = await OfflineLicenseService.instance.deviceCode();
      final resposta = await http
          .get(
            Uri.parse(
              '$_kPainelBaseUrl/api/premium/cota?deviceCode=$deviceCode',
            ),
          )
          .timeout(const Duration(seconds: 10));
      if (resposta.statusCode != 200) return;
      final dados = jsonDecode(utf8.decode(resposta.bodyBytes)) as Map;
      if (!mounted) return;
      setState(() {
        _cotaRestante = dados['restantes'] as int?;
        _cotaLimite = (dados['limite'] as int?) ?? _cotaLimite;
      });
    } catch (e) {
      // Sem cota confirmada: a checagem real acontece de novo na instalação,
      // então uma falha aqui só atrasa o banner informativo, não bloqueia.
      logErroTratado('TelaEditaisPremium._atualizarCotaGratuita', e);
    }
  }

  /// Tenta consumir 1 edital da cota Premium gratuita deste dispositivo.
  /// Retorna `true` quando autorizado (assinante sempre é autorizado sem
  /// consumir nada). Atualiza `_cotaRestante` com o valor confirmado pelo
  /// servidor, que é a fonte da verdade (nunca o contador local).
  Future<bool> _consumirCotaGratuita(String editalId) async {
    if (PremiumGate.instance.currentValue) return true;
    try {
      final deviceCode = await OfflineLicenseService.instance.deviceCode();
      final resposta = await http
          .post(
            Uri.parse('$_kPainelBaseUrl/api/premium/cota'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'deviceCode': deviceCode, 'editalId': editalId}),
          )
          .timeout(const Duration(seconds: 10));
      final dados = jsonDecode(utf8.decode(resposta.bodyBytes)) as Map;
      if (mounted) {
        setState(() {
          _cotaRestante = dados['restantes'] as int?;
        });
      }
      return dados['permitido'] == true;
    } catch (e) {
      // Sem confirmação do servidor, não libera: evita burlar a cota
      // offline reinstalando o app ou desligando a internet na hora certa.
      logErroTratado('TelaEditaisPremium._consumirCotaGratuita', e);
      return false;
    }
  }

  Future<void> _executarLimpezaDuplicados() async {
    final removidos = await LimpezaDuplicadosService.executar(
      removerDoSqlite: (id, materiaIds) =>
          DatabaseHelper.instance.excluirConcursoLocal(id, materiaIds),
    );
    if (removidos > 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$removidos concurso(s) duplicado(s) removido(s) automaticamente.',
          ),
          backgroundColor: Colors.blueGrey,
        ),
      );
    }
  }

  /// Carrega o catálogo: primeiro tenta usar o cache local (para exibição
  /// instantânea e funcionamento offline), depois busca na internet os
  /// editais mais atuais. A requisição não recebe parâmetro de cache-busting:
  /// o painel único já declara `Cache-Control: public, max-age=300` para
  /// `catalog.json`, e um `?t=<timestamp>` aqui anularia esse cache a cada
  /// abertura de tela, forçando o caminho frio da Vercel sempre (issue #25).
  Future<void> _carregarCatalogo() async {
    setState(() {
      // Só mostra o spinner de tela cheia se ainda não temos nada exibido
      _carregando = _itens.isEmpty;
      _erro = null;
    });

    final prefs = await AppStorage.getInstance();

    // 1. Tenta usar o cache do catálogo primeiro para carregamento instantâneo
    final cacheJson = prefs.getString(_kChaveCacheCatalogo);
    if (cacheJson != null && cacheJson.isNotEmpty) {
      final cronometroCache = Stopwatch()..start();
      try {
        final dadosCache = jsonDecode(cacheJson);
        final catalogo =
            await CatalogoPremiumSecurity.validarCatalogoParaListagem(
              dadosCache,
              tamanhoResposta: utf8.encode(cacheJson).length,
            );
        await _popularItens(
          catalogo,
          prefs,
          catalogoAssinado:
              dadosCache is Map &&
              dadosCache.containsKey('version') &&
              dadosCache.containsKey('payload') &&
              dadosCache.containsKey('signature'),
        );
        setState(() {
          _carregando = false;
          _offline =
              true; // até confirmar com o servidor, tratamos como offline
        });
      } catch (e) {
        // cache corrompido, ignora e segue para tentar a rede
        logErroTratado('TelaEditaisPremium._carregarCatalogo[cache]', e);
      } finally {
        cronometroCache.stop();
        logTempo(
          'TelaEditaisPremium._carregarCatalogo[cache] (validar+popular)',
          cronometroCache.elapsed,
        );
      }
    }

    // 2. Tenta atualizar da internet. Sem parâmetro de cache-busting: deixa
    // o CDN da Vercel responder do cache (max-age=300) em vez de pagar o
    // caminho frio a cada abertura de tela.
    final cronometroRede = Stopwatch()..start();
    try {
      final bytes = await baixarPremiumLimitado(
        uriCatalogoPremium(),
        limiteBytes: CatalogoPremiumSecurity.tamanhoMaximoCatalogo,
        timeoutTotal: const Duration(seconds: 15),
        timeoutInatividade: const Duration(seconds: 5),
      );
      logTempo(
        'TelaEditaisPremium._carregarCatalogo[rede] (fetch http)',
        cronometroRede.elapsed,
      );
      final corpo = utf8.decode(bytes);
      final dados = jsonDecode(corpo);
      final cronometroValidacao = Stopwatch()..start();
      final catalogo =
          await CatalogoPremiumSecurity.validarCatalogoParaListagem(
            dados,
            tamanhoResposta: bytes.length,
          );
      logTempo(
        'TelaEditaisPremium._carregarCatalogo[rede] (validarCatalogoParaListagem)',
        cronometroValidacao.elapsed,
      );

      await prefs.setString(_kChaveCacheCatalogo, corpo);
      final catalogoAssinado =
          dados is Map &&
          dados.containsKey('version') &&
          dados.containsKey('payload') &&
          dados.containsKey('signature');
      final cronometroPopular = Stopwatch()..start();
      await _popularItens(catalogo, prefs, catalogoAssinado: catalogoAssinado);
      logTempo(
        'TelaEditaisPremium._carregarCatalogo[rede] (_popularItens)',
        cronometroPopular.elapsed,
      );

      setState(() {
        _carregando = false;
        _offline = false;
        _erro = null;
      });
    } catch (e) {
      // Falha de rede ao buscar o catálogo atualizado. Loga sempre; a UI
      // só mostra erro bloqueante quando não há cache pra cair de volta
      // (ramo abaixo) — senão segue offline silenciosamente.
      logErroTratado('TelaEditaisPremium._carregarCatalogo[rede]', e);
      if (cacheJson == null) {
        // Não tínhamos nada em cache e a rede falhou: aí sim é erro bloqueante
        setState(() {
          _erro =
              'Não foi possível carregar a biblioteca premium. Verifique sua internet e tente de novo.';
          _carregando = false;
        });
      } else {
        // Já exibimos o cache acima; só avisa discretamente que está offline
        setState(() {
          _carregando = false;
          _offline = true;
        });
      }
    } finally {
      cronometroRede.stop();
      logTempo(
        'TelaEditaisPremium._carregarCatalogo[rede] (total, inclui timeout/erro)',
        cronometroRede.elapsed,
      );
    }
  }

  /// Normaliza a lista de editais e atualiza o Set de instalados a partir
  /// dos concursos já salvos localmente.
  Future<void> _popularItens(
    dynamic dados,
    AppStorage prefs, {
    required bool catalogoAssinado,
  }) async {
    final lista = (dados is Map && dados['editais'] is List)
        ? dados['editais'] as List
        : [];
    final versaoCatalogo = dados is Map ? dados['version'] : null;
    final itens = lista
        .whereType<Map>()
        .map((item) {
          final normalizado = Map<String, dynamic>.from(item);
          normalizado['catalogVersion'] = versaoCatalogo;
          normalizado['catalogoAssinado'] = catalogoAssinado;
          return _normalizarItem(normalizado);
        })
        .where(
          (i) =>
              i['estado'] == 'pendente' ||
              (i['fileUrl'] ?? '').toString().isNotEmpty,
        )
        .toList();

    // Só os ids: nenhuma outra coluna é necessária para marcar o que já
    // está instalado (issue #24).
    final instaladosAtivos = await DatabaseHelper.instance.getConcursosIds();

    if (!mounted) return;
    setState(() {
      _itens = itens;
      _instalados = instaladosAtivos;
    });
  }

  String _resolverUrl(String? valor) =>
      normalizarUrlPremium(valor, baseUrl: _kCatalogUrl);

  String _resolverImagemUrl(String? valor) {
    final url = _resolverUrl(valor);
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != Uri.parse(_kPainelBaseUrl).host ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort) {
      return '';
    }
    return url;
  }

  Map<String, dynamic> _normalizarItem(Map<String, dynamic> item) {
    // O catálogo é publicado por um repositório de terceiro e 10 editais ainda
    // chegam com resíduo do parser: banca decorativa de `=`, cargo com o rótulo
    // da ficha e título vazio. Limpa antes de derivar os campos exibidos, sem
    // tocar nos campos de integridade.
    final limpo = CatalogoPremiumSecurity.limparParaExibicao(item);
    final titulo =
        (limpo['titulo'] ?? limpo['orgao'] ?? limpo['nome'] ?? 'Edital Premium')
            .toString()
            .trim();
    final cargo = (limpo['cargo'] ?? '').toString().trim();
    final banca = (limpo['banca'] ?? '').toString().trim();
    final orgao = (limpo['orgao'] ?? '').toString().trim();
    final ano = limpo['ano']?.toString() ?? '';
    final dataProva =
        (limpo['dataProva'] ??
                limpo['dataDaProva'] ??
                limpo['provaData'] ??
                limpo['examDate'] ??
                limpo['dataProvaObjetiva'])
            ?.toString();
    final salario =
        (limpo['salario'] ??
                limpo['salarioInicial'] ??
                limpo['remuneracao'] ??
                limpo['remuneracaoInicial'] ??
                limpo['salary'] ??
                limpo['vencimento'])
            ?.toString();
    final tags = (limpo['tags'] is List)
        ? (limpo['tags'] as List).map((t) => t.toString()).toList()
        : <String>[];

    return {
      'id': (limpo['id'] ?? _slug([titulo, cargo, ano].join(' '))).toString(),
      'titulo': titulo,
      'cargo': cargo,
      'banca': banca,
      'orgao': orgao,
      'ano': ano,
      'dataProva': dataProva,
      'salario': salario,
      'tags': tags,
      'imageUrl': _resolverImagemUrl(limpo['imagem']?.toString()),
      'fileUrl': _resolverUrl(limpo['arquivo']?.toString()),
      'sha256': (limpo['sha256'] ?? '').toString().toLowerCase(),
      'tamanhoBytes': limpo['tamanhoBytes'],
      'catalogVersion':
          limpo['catalogVersion'] ?? CatalogoPremiumSecurity.versaoSchema,
      'catalogoAssinado': limpo['catalogoAssinado'] == true,
      'estado': limpo['estado'] ?? 'legado',
      'materiais': limpo['materiais'] is List
          ? (limpo['materiais'] as List).length
          : 0,
    };
  }

  String _slug(String texto) =>
      texto.toLowerCase().trim().replaceAll(RegExp(r'[^a-z0-9]+'), '-');

  List<Map<String, dynamic>> get _itensFiltrados {
    if (_busca.trim().isEmpty) return _itens;
    final termo = _busca.toLowerCase();
    return _itens.where((i) {
      final texto =
          '${i['id']} ${i['titulo']} ${i['cargo']} ${i['banca']} ${i['orgao']}'
              .toLowerCase();
      return texto.contains(termo);
    }).toList();
  }

  /// Instala um edital premium buscando sempre a versão mais recente na internet,
  /// com fallback para o cache local caso esteja offline.
  Future<void> _instalar(Map<String, dynamic> item) async {
    final id = item['id'].toString();
    // Só os ids: idem #24, nenhuma coluna pesada é necessária para checar
    // se o edital já está instalado.
    if ((await DatabaseHelper.instance.getConcursosIds()).contains(id)) {
      if (mounted) {
        setState(() => _instalados.add(id));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Este edital já está instalado.')),
        );
      }
      return;
    }
    setState(() => _instalandoId = id);
    final prefs = await AppStorage.getInstance();
    final chaveCacheEdital = '$_kPrefixoCacheEdital$id';

    try {
      final cacheCatalogo = prefs.getString(_kChaveCacheCatalogo);
      if (cacheCatalogo == null) {
        throw const FormatException(
          'Catálogo assinado indisponível para instalação.',
        );
      }
      final editalAssinado =
          await CatalogoPremiumSecurity.validarItemParaInstalacao(
            jsonDecode(cacheCatalogo),
            id: id,
          );
      final urlAssinada = _resolverUrl(editalAssinado['arquivo'] as String);
      if (item['fileUrl'] != urlAssinada) {
        throw const FormatException(
          'Arquivo não corresponde ao catálogo assinado.',
        );
      }
      if (!PremiumGate.instance.currentValue) {
        final autorizado = await _consumirCotaGratuita(id);
        if (!autorizado) {
          if (mounted) {
            setState(() => _instalandoId = null);
            await PaywallSheet.show(context);
          }
          return;
        }
      }
      String conteudo = '';
      bool baixouComSucesso = false;
      Map<String, dynamic>? dadosValidados;

      // Tenta baixar a versão mais atualizada da internet primeiro.
      // Se o upstream vier em HTTP, converte para HTTPS e tenta uma segunda chance.
      try {
        final urlsTentativas = <String>{urlAssinada};

        final urlOriginal = (editalAssinado['arquivo'] as String).trim();
        if (urlOriginal.startsWith('http://')) {
          urlsTentativas.add(urlOriginal.replaceFirst('http://', 'https://'));
        }

        for (final url in urlsTentativas.where((u) => u.isNotEmpty)) {
          final bytes = await baixarPremiumLimitado(
            uriDownloadPremium(url),
            limiteBytes: CatalogoPremiumSecurity.tamanhoMaximoArquivo,
            timeoutTotal: const Duration(seconds: 20),
            timeoutInatividade: const Duration(seconds: 5),
          );
          dadosValidados = await _validarArquivoDoItem(item, bytes);
          conteudo = utf8.decode(bytes);
          await prefs.setString(chaveCacheEdital, conteudo);
          baixouComSucesso = true;
          break;
        }
      } catch (e) {
        // Falha na rede, tentará usar o cache logo abaixo
        logErroTratado('TelaEditaisPremium._instalar[download]', e);
      }

      // Se falhou na rede, recorre ao cache local
      if (!baixouComSucesso) {
        final cacheado = prefs.getString(chaveCacheEdital);
        if (cacheado != null && cacheado.isNotEmpty) {
          conteudo = cacheado;
        } else {
          throw Exception(
            'Sem conexão com a internet e edital não disponível offline.',
          );
        }
      }

      // O download já foi validado acima; só o cache local ainda precisa.
      final dados =
          dadosValidados ??
          await _validarArquivoDoItem(
            item,
            Uint8List.fromList(utf8.encode(conteudo)),
          );

      await _importarConcursoCompleto(dados, idCatalogo: id);
      await prefs.setString(
        '$_kPrefixoMetadataEdital$id',
        jsonEncode({
          'catalogVersion': CatalogoPremiumSecurity.versaoSchema,
          'sha256': editalAssinado['sha256'],
          'tamanhoBytes': editalAssinado['tamanhoBytes'],
        }),
      );

      if (mounted) {
        setState(() {
          _instalados.add(id);
          _instalandoId = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '"${item['titulo']}" instalado! Confira na tela inicial.',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      // Usuário já vê a mensagem de erro na SnackBar abaixo; loga também
      // para diferenciar falhas de rede de formato de arquivo inválido.
      logErroTratado('TelaEditaisPremium._instalar', e);
      if (mounted) {
        setState(() => _instalandoId = null);
        final semRede =
            e.toString().contains('SocketException') ||
            e.toString().contains('Failed host lookup');
        final mensagem = semRede
            ? 'Sem conexão com a internet. Conecte-se para baixar este edital.'
            : 'Não foi possível instalar: $e';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(mensagem), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<Map<String, dynamic>> _validarArquivoDoItem(
    Map<String, dynamic> item,
    Uint8List bytes,
  ) async {
    final cacheCatalogo = (await AppStorage.getInstance()).getString(
      _kChaveCacheCatalogo,
    );
    if (cacheCatalogo == null) {
      throw const FormatException(
        'Catálogo assinado indisponível para instalação.',
      );
    }
    return CatalogoPremiumSecurity.validarArquivoDoCatalogo(
      jsonDecode(cacheCatalogo),
      id: item['id'].toString(),
      bytes: bytes,
    );
  }

  Future<void> _importarConcursoCompleto(
    Map dados, {
    String? idCatalogo,
  }) async {
    final rawConcurso =
        dados['concurso'] ?? dados['edital'] ?? dados['concursoPublico'];
    final cData = rawConcurso is Map
        ? Map<String, dynamic>.from(rawConcurso)
        : Map<String, dynamic>.from(dados);
    final agora = DateTime.now();

    final concursoId =
        idCatalogo ??
        cData['id']?.toString() ??
        cData['idConcurso']?.toString() ??
        cData['concursoId']?.toString() ??
        'concurso_${agora.microsecondsSinceEpoch}';

    String? dataProvaNormalizada;
    final dataProvaRaw = cData['dataProva']?.toString() ?? '';
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(dataProvaRaw);
    if (match != null) {
      dataProvaNormalizada = '${match[1]}-${match[2]}-${match[3]}';
    }

    final novoConcurso = <String, dynamic>{
      'id': concursoId,
      'nome':
          (cData['nome'] ??
                  cData['titulo'] ??
                  cData['orgao'] ??
                  'Novo Concurso')
              .toString(),
      'cargo': (cData['cargo'] ?? '').toString(),
      'salario': (cData['salario'] ?? '').toString(),
      'banca': (cData['banca'] ?? '').toString(),
      'logoBase64': (cData['logoBase64'] ?? '').toString(),
      'logoEmoji': (cData['logoEmoji'] ?? '').toString(),
      'dataProva': dataProvaNormalizada,
      'localProva': (cData['localProva'] ?? '').toString(),
      'preEdital': dataProvaNormalizada == null && cData['preEdital'] != false,
      'contarEstatisticas': true,
      'origem': 'premium',
      'criadoEm': agora.toIso8601String(),
    };

    final novasMaterias = <Map<String, dynamic>>[];
    final novosTopicos = <Map<String, dynamic>>[];
    final novosSubtopicos = <Map<String, dynamic>>[];

    final rawMaterias =
        dados['materias'] ??
        dados['disciplinas'] ??
        cData['materias'] ??
        cData['disciplinas'];
    final sourceMaterias = rawMaterias is List ? rawMaterias : const [];
    for (final m in sourceMaterias) {
      if (m is! Map) continue;

      final materiaId =
          m['id']?.toString() ??
          m['idMateria']?.toString() ??
          'materia_${agora.microsecondsSinceEpoch}_${novasMaterias.length}';
      novasMaterias.add({
        'id': materiaId,
        'concursoId': concursoId,
        'nome': (m['nome'] ?? 'Matéria').toString(),
      });

      final rawTopicos = m['topicos'] ?? m['assuntos'] ?? m['conteudos'];
      final sourceTopicos = rawTopicos is List ? rawTopicos : const [];
      for (final t in sourceTopicos) {
        if (t is! Map) continue;

        final topicoId =
            t['id']?.toString() ??
            t['idTopico']?.toString() ??
            'topico_${agora.microsecondsSinceEpoch}_${novosTopicos.length}';
        novosTopicos.add({
          'id': topicoId,
          'materiaId': materiaId,
          'nome': (t['nome'] ?? 'Tópico').toString(),
          'estudado': false,
        });

        final rawSubtopicos = t['subtopicos'] ?? t['subtemas'];
        final sourceSubtopicos = rawSubtopicos is List
            ? rawSubtopicos
            : const [];
        for (final s in sourceSubtopicos) {
          if (s is! Map) continue;

          final subtopicoId =
              s['id']?.toString() ??
              s['idSubtopico']?.toString() ??
              'subtopico_${agora.microsecondsSinceEpoch}_${novosSubtopicos.length}';
          novosSubtopicos.add({
            'id': subtopicoId,
            'topicoId': topicoId,
            'nome': (s['nome'] ?? 'Subtópico').toString(),
            'estudado': false,
          });
        }
      }
    }

    final prefs = await AppStorage.getInstance();

    Future<List<dynamic>> ler(String chave) async {
      final json = prefs.getString(chave);
      if (json == null || json.isEmpty) return [];
      try {
        final d = jsonDecode(json);
        return d is List ? d : [];
      } catch (e) {
        // Coleção salva em formato antigo/corrompido: trata como vazia —
        // a importação do edital premium segue em frente sem essa fonte.
        logErroTratado('TelaEditaisPremium._importarConcursoCompleto.ler', e);
        return [];
      }
    }

    // Só os ids: idem #24, essa checagem também não precisa da linha
    // completa do concurso.
    final eraReinstalacao = (await DatabaseHelper.instance.getConcursosIds())
        .contains(concursoId);

    final excluidos = await ler('ct_excluidos_concursos');
    final excluidosFiltrados = excluidos.where((e) {
      if (e is Map) return e['id'].toString() != concursoId;
      return true;
    }).toList();
    await prefs.setString(
      'ct_excluidos_concursos',
      jsonEncode(excluidosFiltrados),
    );

    var materiasAtuais = await ler('ct_materias');
    var topicosAtuais = await ler('ct_topicos');
    var subtopicosAtuais = await ler('ct_subtopicos');

    if (eraReinstalacao) {
      final materiaIdsAntigas = materiasAtuais
          .whereType<Map>()
          .where((m) => m['concursoId'].toString() == concursoId)
          .map((m) => m['id'].toString())
          .toSet();

      materiasAtuais = materiasAtuais
          .where((m) => !(m is Map && m['concursoId'].toString() == concursoId))
          .toList();
      topicosAtuais = topicosAtuais
          .where(
            (t) =>
                !(t is Map &&
                    materiaIdsAntigas.contains(t['materiaId'].toString())),
          )
          .toList();
      subtopicosAtuais = subtopicosAtuais
          .where(
            (s) =>
                !(s is Map &&
                    topicosAtuais.any((t) => t['id'] == s['topicoId'])),
          )
          .toList();
    }

    if (novosTopicos.isNotEmpty) topicosAtuais.addAll(novosTopicos);
    await prefs.setString('ct_topicos', jsonEncode(topicosAtuais));

    if (novosSubtopicos.isNotEmpty) subtopicosAtuais.addAll(novosSubtopicos);
    await prefs.setString('ct_subtopicos', jsonEncode(subtopicosAtuais));

    if (novasMaterias.isEmpty) {
      throw StateError('O edital não contém matérias/disciplinas importáveis.');
    }

    await DatabaseHelper.instance.substituirConcursoComMaterias(
      novoConcurso,
      novasMaterias,
    );
    await prefs.atualizarTabelasPrincipaisNoCache();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Editais Premium'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _carregarCatalogo,
          ),
        ],
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : _erro != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _erro!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _carregarCatalogo,
                      child: const Text('Tentar de novo'),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                if (!PremiumGate.instance.currentValue && _cotaRestante != null)
                  Container(
                    width: double.infinity,
                    color: Colors.amber.withValues(alpha: 0.15),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.workspace_premium_outlined,
                          size: 14,
                          color: Colors.amber,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _cotaRestante! > 0
                                ? '${_cotaRestante!}/$_cotaLimite editais Premium grátis restantes este mês'
                                : 'Cota de $_cotaLimite editais Premium grátis do mês esgotada.',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.brown,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _abrirLoginAssinante(context),
                          child: const Text(
                            'Ser assinante',
                            style: TextStyle(fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_offline)
                  Container(
                    width: double.infinity,
                    color: Colors.orange.withValues(alpha: 0.15),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Row(
                      children: const [
                        Icon(Icons.wifi_off, size: 14, color: Colors.orange),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Mostrando última lista salva. Conecte-se para atualizar.',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.orange,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Buscar por nome, cargo ou banca...',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _busca = v),
                  ),
                ),
                Expanded(
                  child: _itensFiltrados.isEmpty
                      ? const Center(
                          child: Text(
                            'Nenhum edital encontrado.',
                            style: TextStyle(color: Colors.grey),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _carregarCatalogo,
                          child: ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            itemCount: _itensFiltrados.length,
                            itemBuilder: (context, index) =>
                                _cartaoItem(_itensFiltrados[index]),
                          ),
                        ),
                ),
              ],
            ),
    );
  }

  Future<void> _abrirLoginAssinante(BuildContext context) async {
    final entrou = await TelaLoginAssinante.show(context);
    if (!mounted || entrou != true) return;
    await _carregarCatalogo();
  }

  /// Materiais só saem do envelope assinado guardado, nunca da lista exibida.
  Future<void> _abrirMateriais(Map<String, dynamic> item) async {
    final id = item['id'].toString();
    try {
      final cache = (await AppStorage.getInstance()).getString(
        _kChaveCacheCatalogo,
      );
      if (cache == null) {
        throw const FormatException('Catálogo assinado indisponível.');
      }
      final assinado = await CatalogoPremiumSecurity.validarItemParaInstalacao(
        jsonDecode(cache),
        id: id,
      );
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TelaMateriais(
            titulo: item['titulo'].toString(),
            materiais: MaterialPremium.doItem(
              assinado,
              resolverUrl: _resolverUrl,
            ),
          ),
        ),
      );
    } catch (e) {
      logErroTratado('TelaEditaisPremium._abrirMateriais', e);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Materiais indisponíveis no momento.')),
      );
    }
  }

  Widget _cartaoItem(Map<String, dynamic> item) {
    final id = item['id'].toString();
    final jaInstalado = _instalados.contains(id);
    final instalandoAgora = _instalandoId == id;
    final tags = (item['tags'] as List<String>);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: (item['imageUrl'] as String).isNotEmpty
                  ? Image.network(
                      item['imageUrl'],
                      width: 56,
                      height: 56,
                      cacheWidth: larguraDecodificacaoCapa(
                        MediaQuery.devicePixelRatioOf(context),
                      ),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => _placeholderLogo(item),
                    )
                  : _placeholderLogo(item),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item['titulo'],
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if ((item['cargo'] as String).isNotEmpty)
                    Text(
                      item['cargo'],
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if ((item['banca'] as String).isNotEmpty)
                        _tagPequena(item['banca']),
                      if (item['salario'] != null &&
                          item['salario'].toString().isNotEmpty)
                        _tagPequena('R\$ ${item['salario']}'),
                      ...tags.take(2).map((t) => _tagPequena(t)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: jaInstalado
                        ? OutlinedButton.icon(
                            onPressed: null,
                            icon: const Icon(Icons.check, size: 16),
                            label: const Text('Instalado'),
                          )
                        : item['estado'] == 'pendente'
                        ? OutlinedButton.icon(
                            onPressed: null,
                            icon: const Icon(Icons.hourglass_empty, size: 16),
                            label: const Text('Arquivo pendente'),
                          )
                        : item['catalogoAssinado'] != true
                        ? OutlinedButton.icon(
                            onPressed: null,
                            icon: const Icon(Icons.lock_outline, size: 16),
                            label: const Text('Aguardando catálogo assinado'),
                          )
                        : ElevatedButton.icon(
                            onPressed: instalandoAgora
                                ? null
                                : () => _instalar(item),
                            icon: instalandoAgora
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.download, size: 16),
                            label: Text(
                              instalandoAgora ? 'Instalando...' : 'Instalar',
                            ),
                          ),
                  ),
                  if (item['catalogoAssinado'] == true &&
                      (item['materiais'] as int) > 0)
                    TextButton.icon(
                      onPressed: () => PremiumGate.instance.currentValue
                          ? _abrirMateriais(item)
                          : PaywallSheet.show(context),
                      icon: const Icon(Icons.headphones, size: 16),
                      label: Text('Materiais (${item['materiais']})'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _placeholderLogo(Map<String, dynamic> item) {
    final cargo = (item['cargo'] as String).toLowerCase();
    final orgao = (item['orgao'] as String).toLowerCase();
    final banca = (item['banca'] as String).toLowerCase();
    final texto = '$cargo $orgao $banca';

    IconData icone;
    Color cor;

    if (_contemAlguma(texto, [
      'soldado',
      'policial',
      'guarda',
      'gcm',
      'pm ',
      'delegado',
      'investigador',
      'perito',
      'penal',
    ])) {
      icone = Icons.local_police;
      cor = Colors.indigo;
    } else if (_contemAlguma(texto, ['bombeiro', 'cbm'])) {
      icone = Icons.local_fire_department;
      cor = Colors.deepOrange;
    } else if (_contemAlguma(texto, [
      'cadete',
      'sargento',
      'espcex',
      'eags',
      'militar',
      'oficial de estado',
    ])) {
      icone = Icons.military_tech;
      cor = Colors.brown;
    } else if (_contemAlguma(texto, [
      'banc',
      'caixa',
      'bnb',
      'banrisul',
      'banco do brasil',
      'escriturário',
      'escriturario',
    ])) {
      icone = Icons.account_balance_wallet;
      cor = Colors.green;
    } else if (_contemAlguma(texto, [
      'advogado',
      'jurídic',
      'juridic',
      'direito',
      'oab',
      'defensoria',
    ])) {
      icone = Icons.gavel;
      cor = Colors.deepPurple;
    } else if (_contemAlguma(texto, [
      'ti ',
      'tecnologia',
      'sistemas',
      'desenvolv',
      'informática',
      'informatica',
      'software',
      'programação',
      'programacao',
    ])) {
      icone = Icons.computer;
      cor = Colors.blue;
    } else if (_contemAlguma(texto, ['engenheiro', 'engenharia'])) {
      icone = Icons.engineering;
      cor = Colors.teal;
    } else if (_contemAlguma(texto, [
      'auditor',
      'fiscal',
      'receita',
      'tributári',
      'tributari',
    ])) {
      icone = Icons.request_quote;
      cor = Colors.amber.shade800;
    } else if (_contemAlguma(texto, [
      'judiciári',
      'judiciari',
      'tribunal',
      'tj',
      'trf',
      'tst',
    ])) {
      icone = Icons.balance;
      cor = Colors.blueGrey.shade700;
    } else if (_contemAlguma(texto, ['censitári', 'censitari', 'ibge'])) {
      icone = Icons.groups;
      cor = Colors.cyan.shade700;
    } else if (_contemAlguma(texto, [
      'administrativ',
      'assistente',
      'agente social',
      'escrevente',
    ])) {
      icone = Icons.badge;
      cor = Colors.blueGrey;
    } else {
      icone = Icons.account_balance;
      cor = Colors.blueGrey;
    }

    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icone, color: cor),
    );
  }

  bool _contemAlguma(String texto, List<String> termos) =>
      termos.any((t) => texto.contains(t));

  Widget _tagPequena(String texto) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: Colors.blueAccent.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      texto,
      style: const TextStyle(
        fontSize: 9,
        color: Colors.blueAccent,
        fontWeight: FontWeight.bold,
      ),
    ),
  );
}

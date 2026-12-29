import '../servicos/fonte_documentos.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:url_launcher/url_launcher.dart';

import '../db/app_storage.dart';
import '../db/database_helper.dart';
import '../servicos/recursos_service.dart';
import 'arquivos/biblioteca_arquivos.dart';
import 'arquivos/sincronizador_arquivos.dart';
import 'core/sync_engine.dart';
import 'core/sync_store.dart';
import 'core/sync_transport.dart';
import 'drive/drive_transport.dart';
import 'drive/google_auth.dart';
import 'webdav/webdav_transport.dart';

enum EstadoSync { naoConfigurado, desconectado, ocioso, sincronizando, erro }

/// Para onde os dados são sincronizados.
enum ProvedorSync {
  googleDrive('Google Drive'),
  webdav('WebDAV (Nextcloud e similares)');

  const ProvedorSync(this.nome);
  final String nome;
}

/// Endereço e credenciais de um servidor WebDAV.
class WebDavCredenciais {
  const WebDavCredenciais({
    required this.url,
    required this.usuario,
    required this.senha,
  });

  final String url;
  final String usuario;
  final String senha;

  /// Identifica o destino: trocar de servidor reinicia o estado remoto.
  String get identidade => 'webdav:${url.trim().toLowerCase()}|$usuario';
}

/// Onde as credenciais do WebDAV ficam guardadas.
abstract class WebDavStore {
  Future<WebDavCredenciais?> ler();
  Future<void> salvar(WebDavCredenciais c);
  Future<void> apagar();
}

/// Guarda em `app_settings` (fora do backup do Android).
class _WebDavNoBanco implements WebDavStore {
  static const _url = 'sync.webdav.url';
  static const _usuario = 'sync.webdav.usuario';
  static const _senha = 'sync.webdav.senha';

  @override
  Future<WebDavCredenciais?> ler() async {
    final db = DatabaseHelper.instance;
    final url = await db.lerConfiguracao(_url);
    final usuario = await db.lerConfiguracao(_usuario);
    final senha = await db.lerConfiguracao(_senha);
    if (url == null || url.isEmpty || usuario == null || senha == null) {
      return null;
    }
    return WebDavCredenciais(url: url, usuario: usuario, senha: senha);
  }

  @override
  Future<void> salvar(WebDavCredenciais c) async {
    final db = DatabaseHelper.instance;
    await db.salvarConfiguracao(_url, c.url);
    await db.salvarConfiguracao(_usuario, c.usuario);
    await db.salvarConfiguracao(_senha, c.senha);
  }

  @override
  Future<void> apagar() async {
    final db = DatabaseHelper.instance;
    await db.removerConfiguracao(_url);
    await db.removerConfiguracao(_usuario);
    await db.removerConfiguracao(_senha);
  }
}

/// Guarda o refresh token em `app_settings` (fora do backup do Android).
class _TokenNoBanco implements TokenStore {
  static const _chave = 'sync.google.refresh';

  @override
  Future<String?> lerRefreshToken() async {
    final v = await DatabaseHelper.instance.lerConfiguracao(_chave);
    return v == null || v.isEmpty ? null : v;
  }

  @override
  Future<void> salvarRefreshToken(String token) =>
      DatabaseHelper.instance.salvarConfiguracao(_chave, token);

  @override
  Future<void> apagar() => DatabaseHelper.instance.removerConfiguracao(_chave);
}

/// Orquestra login, gatilhos e execução da sincronização.
class SyncService extends ChangeNotifier {
  SyncService({
    GoogleAuth? auth,
    GoogleOAuthConfig config = GoogleOAuthConfig.doAmbiente,
    Future<Database> Function()? banco,
    SyncTransport Function(GoogleAuth)? transporte,
    WebDavStore? webdav,
    SyncTransport Function(WebDavCredenciais)? transporteWebDav,
    Future<void> Function()? aoReceberDados,
    BibliotecaArquivos? biblioteca,
    Future<List<Map<String, dynamic>>> Function()? lerRecursos,
    Future<void> Function(String, Map<String, dynamic>)? atualizarRecurso,
    this.intervalo = const Duration(seconds: 15),
  }) : _config = config,
       _biblioteca =
           biblioteca ??
           BibliotecaArquivos(fonte: fonteDocumentosDaPlataforma()),
       _lerRecursos = lerRecursos ?? RecursosService.listarRecursos,
       _atualizarRecurso = atualizarRecurso ?? RecursosService.atualizarCampos,
       _banco = banco ?? (() => DatabaseHelper.instance.database),
       _webdav = webdav ?? _WebDavNoBanco(),
       _transporteWebDav = transporteWebDav ?? _transporteWebDavPadrao,
       _aoReceber = aoReceberDados ?? _recarregarCache {
    _transporte = transporte;
    _auth =
        auth ??
        GoogleAuth(
          config: config,
          store: _TokenNoBanco(),
          abrirNavegador: (url) =>
              launchUrl(url, mode: LaunchMode.externalApplication),
        );
    _transporte ??= (a) => DriveTransport(token: a.tokenDeAcesso);
  }

  static final SyncService instancia = SyncService();

  static Future<void> _recarregarCache() async =>
      (await AppStorage.getInstance()).recarregarDoBanco();

  static SyncTransport _transporteWebDavPadrao(WebDavCredenciais c) =>
      WebDavTransport(
        url: Uri.parse(c.url.trim()),
        usuario: c.usuario,
        senha: c.senha,
      );

  static const _chaveProvedor = 'sync.provedor';
  static const _chaveDestino = 'sync.destino';

  final GoogleOAuthConfig _config;
  final Future<Database> Function() _banco;
  final WebDavStore _webdav;
  final SyncTransport Function(WebDavCredenciais) _transporteWebDav;
  final Future<void> Function() _aoReceber;
  final BibliotecaArquivos _biblioteca;
  final Future<List<Map<String, dynamic>>> Function() _lerRecursos;
  final Future<void> Function(String, Map<String, dynamic>) _atualizarRecurso;
  final Duration intervalo;
  late final GoogleAuth _auth;
  SyncTransport Function(GoogleAuth)? _transporte;
  WebDavCredenciais? _credenciaisWebDav;
  Timer? _timer;
  bool _ativo = false;
  bool _rodando = false;
  bool _publicarEstadoCompleto = false;

  EstadoSync estado = EstadoSync.desconectado;
  DateTime? ultimoSync;
  String? mensagem;
  ResultadoSync? ultimoResultado;

  /// Envio dos arquivos da biblioteca (PDF, EPUB, notas) na última rodada.
  ResultadoArquivos? ultimoArquivos;
  String? avisoArquivos;

  /// Progresso do "Baixar todos" (nulo quando não está baixando).
  ({int feitos, int total})? baixando;

  /// Serviço escolhido (nulo = ainda não conectou nenhum).
  ProvedorSync? provedor;

  /// Incrementa a cada vez que chegam dados novos de outro aparelho.
  final dadosRecebidos = ValueNotifier<int>(0);

  /// O login do Google só existe em builds com as credenciais embutidas.
  bool get googleDisponivel => _config.configurado;

  /// Compatibilidade: antes só havia o Google.
  bool get configurado => googleDisponivel;

  /// Endereço do servidor WebDAV conectado (para exibir na tela).
  String? get enderecoWebDav => _credenciaisWebDav?.url;

  Future<void> iniciar() async {
    final db = await _banco();
    final store = SyncStore(db);
    final ultimo = await store.configuracao('sync.ultimoSync');
    ultimoSync = DateTime.tryParse(ultimo);

    final salvo = await store.configuracao(_chaveProvedor);
    provedor = switch (salvo) {
      'webdav' => ProvedorSync.webdav,
      'google' => ProvedorSync.googleDrive,
      // Quem já usava o Google antes de existir a escolha de serviço.
      _ when googleDisponivel && await _auth.conectado =>
        ProvedorSync.googleDrive,
      _ => null,
    };

    switch (provedor) {
      case ProvedorSync.webdav:
        _credenciaisWebDav = await _webdav.ler();
        estado = _credenciaisWebDav == null
            ? EstadoSync.desconectado
            : EstadoSync.ocioso;
      case ProvedorSync.googleDrive:
        estado = !googleDisponivel
            ? EstadoSync.naoConfigurado
            : await _auth.conectado
            ? EstadoSync.ocioso
            : EstadoSync.desconectado;
      case null:
        estado = EstadoSync.desconectado;
    }
    notifyListeners();
    if (estado == EstadoSync.ocioso) {
      _ligarGatilhos();
      unawaited(sincronizar());
    }
  }

  /// Verifica a cada [intervalo] se há alterações locais pendentes.
  void _ligarGatilhos() {
    _ativo = true;
    _timer?.cancel();
    _timer = Timer.periodic(intervalo, (_) async {
      if (!_ativo || _rodando) return;
      final db = await _banco();
      final pendentes = Sqflite.firstIntValue(
        await db.rawQuery(
          'SELECT (SELECT COUNT(*) FROM sync_dirty) + '
          '(SELECT COUNT(*) FROM sync_outbox)',
        ),
      );
      if ((pendentes ?? 0) > 0) unawaited(sincronizar(completo: false));
    });
  }

  void aoVoltarParaPrimeiroPlano() {
    if (estado == EstadoSync.ocioso || estado == EstadoSync.erro) {
      unawaited(sincronizar());
    }
  }

  /// Conecta a conta Google (abre o navegador).
  Future<void> conectar() async {
    if (!googleDisponivel) return;
    mensagem = null;
    estado = EstadoSync.sincronizando;
    notifyListeners();
    try {
      await _auth.conectar();
      await _definirDestino(ProvedorSync.googleDrive, 'google');
      estado = EstadoSync.ocioso;
      _ligarGatilhos();
      await sincronizar();
    } on GoogleAuthErro catch (e) {
      estado = EstadoSync.desconectado;
      mensagem = e.mensagem;
      notifyListeners();
    } on UnsupportedError catch (e) {
      estado = EstadoSync.desconectado;
      mensagem = e.message?.toString();
      notifyListeners();
    }
  }

  /// Conecta a um servidor WebDAV depois de testar endereço e credenciais.
  Future<void> conectarWebDav({
    required String url,
    required String usuario,
    required String senha,
  }) async {
    mensagem = null;
    final problema = WebDavTransport.validarUrl(url);
    if (problema != null) {
      mensagem = problema;
      notifyListeners();
      return;
    }
    if (usuario.trim().isEmpty || senha.isEmpty) {
      mensagem = 'Informe usuário e senha.';
      notifyListeners();
      return;
    }
    final cred = WebDavCredenciais(
      url: url.trim(),
      usuario: usuario.trim(),
      senha: senha,
    );
    estado = EstadoSync.sincronizando;
    notifyListeners();
    try {
      final t = _transporteWebDav(cred);
      if (t is WebDavTransport) await t.testar();
      await _webdav.salvar(cred);
      _credenciaisWebDav = cred;
      await _definirDestino(ProvedorSync.webdav, cred.identidade);
      estado = EstadoSync.ocioso;
      _ligarGatilhos();
      await sincronizar();
    } on WebDavErro catch (e) {
      estado = EstadoSync.desconectado;
      mensagem = _mensagemWebDav(e);
      notifyListeners();
    }
  }

  /// Guarda o serviço escolhido. Se o destino mudou, esquece o que sabia do
  /// anterior e publica o estado completo no novo na próxima sincronização.
  Future<void> _definirDestino(ProvedorSync p, String destino) async {
    final store = SyncStore(await _banco());
    final anterior = await store.configuracao(
      _chaveDestino,
      padrao: await store.configuracao('sync.snapshotAplicado') == '1'
          ? 'google'
          : '',
    );
    provedor = p;
    await store.salvarConfiguracao(
      _chaveProvedor,
      p == ProvedorSync.webdav ? 'webdav' : 'google',
    );
    if (anterior.isNotEmpty && anterior != destino) {
      await store.reiniciarEstadoRemoto();
      _publicarEstadoCompleto = true;
    }
    await store.salvarConfiguracao(_chaveDestino, destino);
  }

  Future<void> desconectar() async {
    _timer?.cancel();
    _ativo = false;
    if (provedor == ProvedorSync.webdav) {
      await _webdav.apagar();
      _credenciaisWebDav = null;
    } else {
      await _auth.desconectar();
    }
    final store = SyncStore(await _banco());
    await store.removerConfiguracao(_chaveProvedor);
    provedor = null;
    estado = EstadoSync.desconectado;
    mensagem = null;
    notifyListeners();
  }

  String _mensagemWebDav(WebDavErro e) {
    if (e.semConexao) return 'Sem conexão com o servidor. Tentaremos de novo.';
    if (e.autorizacao) return 'Usuário ou senha recusados pelo servidor.';
    if (e.status == 404) {
      return 'Endereço não encontrado no servidor. Confira a URL.';
    }
    if (e.status == 409) return e.mensagem;
    if (e.status == 507) return 'Sem espaço no servidor.';
    return 'Erro no servidor WebDAV (${e.status}).';
  }

  SyncTransport _novoTransporte() {
    if (provedor == ProvedorSync.webdav) {
      return _transporteWebDav(_credenciaisWebDav!);
    }
    return _transporte!(_auth);
  }

  /// Executa uma sincronização. Ignora chamadas concorrentes.
  Future<void> sincronizar({bool completo = true}) async {
    if (_rodando || provedor == null) return;
    if (estado == EstadoSync.desconectado ||
        estado == EstadoSync.naoConfigurado) {
      return;
    }
    if (provedor == ProvedorSync.webdav && _credenciaisWebDav == null) return;
    _rodando = true;
    estado = EstadoSync.sincronizando;
    mensagem = null;
    notifyListeners();
    try {
      final db = await _banco();
      final store = SyncStore(db);
      var id = await store.configuracao('sync.deviceId');
      if (id.isEmpty) {
        id = _novoId();
        await store.salvarConfiguracao('sync.deviceId', id);
      }
      final engine = SyncEngine(
        store: store,
        transport: _novoTransporte(),
        deviceId: id,
      );
      final r = await engine.sincronizar();
      if (_publicarEstadoCompleto || await engine.precisaSnapshot()) {
        await engine.publicarSnapshot();
        _publicarEstadoCompleto = false;
      }
      ultimoResultado = r;
      if (completo ||
          (r.enviadosPorColecao['ct_recursos'] ?? 0) > 0 ||
          (r.recebidosPorColecao['ct_recursos'] ?? 0) > 0) {
        await _enviarArquivos();
      }
      ultimoSync = DateTime.now();
      await store.salvarConfiguracao(
        'sync.ultimoSync',
        ultimoSync!.toIso8601String(),
      );
      if (r.recebidos > 0) {
        await _aoReceber();
        dadosRecebidos.value++;
      }
      estado = EstadoSync.ocioso;
    } on GoogleAuthErro catch (e) {
      estado = e.precisaReconectar ? EstadoSync.desconectado : EstadoSync.erro;
      mensagem = e.mensagem;
    } on DriveErro catch (e) {
      estado = EstadoSync.erro;
      mensagem = e.semConexao
          ? 'Sem conexão. Tentaremos de novo.'
          : e.autorizacao
          ? 'O Google recusou o acesso. Reconecte a conta.'
          : 'Erro no Google Drive (${e.status}).';
    } on WebDavErro catch (e) {
      estado = EstadoSync.erro;
      mensagem = _mensagemWebDav(e);
    } on SyncVersaoIncompativel catch (e) {
      estado = EstadoSync.erro;
      mensagem = e.mensagem;
    } on SyncLoteInvalido catch (e) {
      estado = EstadoSync.erro;
      mensagem = '$e Os dados locais não foram alterados.';
    } catch (e) {
      estado = EstadoSync.erro;
      mensagem = 'Falha inesperada na sincronização.';
      debugPrint('sync: $e');
    } finally {
      _rodando = false;
      notifyListeners();
    }
  }

  /// Arquivos da biblioteca: uma falha aqui não invalida a sincronização dos
  /// dados, só vira um aviso.
  Future<void> _enviarArquivos() async {
    final s = await _sincronizadorArquivos();
    if (s == null) return;
    try {
      ultimoArquivos = await s.enviarPendentes();
      avisoArquivos = ultimoArquivos!.falhas > 0
          ? 'Alguns arquivos da biblioteca não puderam ser enviados.'
          : null;
    } on GoogleAuthErro {
      rethrow;
    } catch (e) {
      avisoArquivos = 'Os arquivos da biblioteca não foram enviados agora.';
      debugPrint('sync arquivos: $e');
    }
  }

  Future<SincronizadorArquivos?> _sincronizadorArquivos() async {
    if (provedor == null) return null;
    if (provedor == ProvedorSync.webdav && _credenciaisWebDav == null) {
      return null;
    }
    final id = await SyncStore(await _banco()).configuracao('sync.deviceId');
    return SincronizadorArquivos(
      dispositivoId: id,
      transporte: _novoTransporte(),
      arquivos: _biblioteca,
      fonte: _biblioteca.fonte,
      lerRecursos: _lerRecursos,
      atualizarRecurso: _atualizarRecurso,
    );
  }

  /// Devolve o arquivo do recurso, baixando da nuvem se só existir lá.
  Future<File> arquivoParaAbrir(Map<String, dynamic> recurso) async {
    final s = await _sincronizadorArquivos();
    if (s == null) {
      final local = await _biblioteca.arquivoLocal(recurso);
      if (local != null) return local;
      throw const ArquivoIndisponivel(
        'O arquivo original não foi encontrado neste aparelho. Conecte a '
        'sincronização (Mais → Sincronização) para baixá-lo da nuvem.',
      );
    }
    try {
      return await s.obter(recurso);
    } on ArquivoIndisponivel {
      rethrow;
    } on GoogleAuthErro {
      throw const ArquivoIndisponivel(
        'Não foi possível acessar a conta Google agora. Tente de novo.',
      );
    } on DriveErro {
      throw const ArquivoIndisponivel(
        'Sem conexão com o Google Drive. Tente de novo.',
      );
    } on WebDavErro {
      throw const ArquivoIndisponivel(
        'Sem conexão com o servidor. Tente de novo.',
      );
    }
  }

  /// Baixa os arquivos que só existem na nuvem. Devolve quantos baixou.
  Future<int> baixarTodosArquivos() async {
    final s = await _sincronizadorArquivos();
    if (s == null || baixando != null) return 0;
    baixando = (feitos: 0, total: 0);
    notifyListeners();
    try {
      return await s.baixarTodos(
        aoAvancar: (f, t) {
          baixando = (feitos: f, total: t);
          notifyListeners();
        },
      );
    } on Object catch (e) {
      debugPrint('baixar arquivos: $e');
      avisoArquivos = 'Não foi possível baixar todos os arquivos agora.';
      return 0;
    } finally {
      baixando = null;
      if (ultimoArquivos != null) {
        ultimoArquivos!.aguardandoDownload = 0;
      }
      notifyListeners();
    }
  }

  String _novoId() {
    final r = Random.secure();
    return List.generate(12, (_) => r.nextInt(36).toRadixString(36)).join();
  }

  @override
  void dispose() {
    _timer?.cancel();
    dadosRecebidos.dispose();
    super.dispose();
  }
}

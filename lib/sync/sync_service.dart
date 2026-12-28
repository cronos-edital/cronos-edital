import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:url_launcher/url_launcher.dart';

import '../db/app_storage.dart';
import '../db/database_helper.dart';
import 'core/sync_engine.dart';
import 'core/sync_store.dart';
import 'core/sync_transport.dart';
import 'drive/drive_transport.dart';
import 'drive/google_auth.dart';

enum EstadoSync { naoConfigurado, desconectado, ocioso, sincronizando, erro }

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

/// Orquestra login, gatilhos e execução da sincronização com o Google Drive.
class SyncService extends ChangeNotifier {
  SyncService({
    GoogleAuth? auth,
    GoogleOAuthConfig config = GoogleOAuthConfig.doAmbiente,
    Future<Database> Function()? banco,
    SyncTransport Function(GoogleAuth)? transporte,
    Future<void> Function()? aoReceberDados,
    this.intervalo = const Duration(seconds: 15),
  }) : _config = config,
       _banco = banco ?? (() => DatabaseHelper.instance.database),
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

  final GoogleOAuthConfig _config;
  final Future<Database> Function() _banco;
  final Future<void> Function() _aoReceber;
  final Duration intervalo;
  late final GoogleAuth _auth;
  SyncTransport Function(GoogleAuth)? _transporte;
  Timer? _timer;
  bool _ativo = false;
  bool _rodando = false;

  EstadoSync estado = EstadoSync.desconectado;
  DateTime? ultimoSync;
  String? mensagem;
  ResultadoSync? ultimoResultado;

  /// Incrementa a cada vez que chegam dados novos de outro aparelho.
  final dadosRecebidos = ValueNotifier<int>(0);

  bool get configurado => _config.configurado;

  Future<void> iniciar() async {
    if (!configurado) {
      estado = EstadoSync.naoConfigurado;
      notifyListeners();
      return;
    }
    final db = await _banco();
    final ultimo = await SyncStore(db).configuracao('sync.ultimoSync');
    ultimoSync = DateTime.tryParse(ultimo);
    estado = await _auth.conectado
        ? EstadoSync.ocioso
        : EstadoSync.desconectado;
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
      if ((pendentes ?? 0) > 0) unawaited(sincronizar());
    });
  }

  void aoVoltarParaPrimeiroPlano() {
    if (estado == EstadoSync.ocioso || estado == EstadoSync.erro) {
      unawaited(sincronizar());
    }
  }

  Future<void> conectar() async {
    if (!configurado) return;
    mensagem = null;
    estado = EstadoSync.sincronizando;
    notifyListeners();
    try {
      await _auth.conectar();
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

  Future<void> desconectar() async {
    _timer?.cancel();
    _ativo = false;
    await _auth.desconectar();
    estado = EstadoSync.desconectado;
    mensagem = null;
    notifyListeners();
  }

  /// Executa uma sincronização. Ignora chamadas concorrentes.
  Future<void> sincronizar() async {
    if (_rodando || !configurado) return;
    if (estado == EstadoSync.desconectado) return;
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
        transport: _transporte!(_auth),
        deviceId: id,
      );
      final r = await engine.sincronizar();
      if (await engine.precisaSnapshot()) await engine.publicarSnapshot();
      ultimoResultado = r;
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

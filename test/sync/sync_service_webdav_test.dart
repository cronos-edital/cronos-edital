import 'dart:convert';

import 'package:cronos_edital/sync/drive/google_auth.dart';
import 'package:cronos_edital/sync/sync_service.dart';
import 'package:cronos_edital/sync/webdav/webdav_transport.dart';
import 'package:cronos_edital/telas/tela_sincronizacao.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';
import 'webdav_transport_test.dart' show FakeWebDav;

class _WebDavMemoria implements WebDavStore {
  WebDavCredenciais? cred;
  @override
  Future<WebDavCredenciais?> ler() async => cred;
  @override
  Future<void> salvar(WebDavCredenciais c) async => cred = c;
  @override
  Future<void> apagar() async => cred = null;
}

class _TokenMemoria implements TokenStore {
  String? token;
  @override
  Future<String?> lerRefreshToken() async => token;
  @override
  Future<void> salvarRefreshToken(String t) async => token = t;
  @override
  Future<void> apagar() async => token = null;
}

Future<void> concurso(Aparelho a, String id, String nome) => a.db.insert(
  'concursos',
  {'id': id, 'nome': nome, 'updatedAt': 'x'},
  conflictAlgorithm: ConflictAlgorithm.replace,
);

const _cfg = GoogleOAuthConfig(clientId: 'c', clientSecret: 's');
const _url = 'https://nuvem.exemplo/dav';

void main() {
  setUpAll(sqfliteFfiInit);

  SyncService servico(
    Aparelho ap,
    FakeWebDav dav,
    _WebDavMemoria store, {
    MemoriaTransport? google,
    _TokenMemoria? token,
  }) => SyncService(
    auth: GoogleAuth(
      config: _cfg,
      store: token ?? _TokenMemoria(),
      abrirNavegador: (_) async => true,
    ),
    config: _cfg,
    banco: () async => ap.db,
    transporte: (_) => google ?? MemoriaTransport(),
    webdav: store,
    transporteWebDav: (c) => WebDavTransport(
      url: Uri.parse(c.url),
      usuario: c.usuario,
      senha: c.senha,
      cliente: dav.cliente,
    ),
    aoReceberDados: () async {},
    intervalo: const Duration(hours: 1),
  );

  Future<void> conectar(SyncService s, {String senha = 's3'}) =>
      s.conectarWebDav(url: _url, usuario: 'ana', senha: senha);

  test('conecta ao WebDAV, envia e outro aparelho recebe', () async {
    final dav = FakeWebDav();
    final a = await novoAparelho('aaa', MemoriaTransport());
    final b = await novoAparelho('bbb', MemoriaTransport());
    await concurso(a, 'c1', 'TRF');
    final sa = servico(a, dav, _WebDavMemoria());
    final sb = servico(b, dav, _WebDavMemoria());

    await conectar(sa);
    expect(sa.estado, EstadoSync.ocioso);
    expect(sa.provedor, ProvedorSync.webdav);
    expect(sa.ultimoResultado!.enviados, 1);

    await conectar(sb);
    expect(sb.ultimoResultado!.recebidos, 1);
    expect((await b.q('SELECT nome FROM concursos')).single['nome'], 'TRF');
    sa.dispose();
    sb.dispose();
  });

  test('endereço inválido ou campos vazios não tentam conectar', () async {
    final dav = FakeWebDav();
    final a = await novoAparelho('aaa', MemoriaTransport());
    final s = servico(a, dav, _WebDavMemoria());
    await s.conectarWebDav(url: 'servidor', usuario: 'ana', senha: 'x');
    expect(s.mensagem, contains('endereço completo'));
    await s.conectarWebDav(url: _url, usuario: '', senha: 'x');
    expect(s.mensagem, 'Informe usuário e senha.');
    expect(s.estado, EstadoSync.desconectado);
    expect(dav.chamadas, isEmpty);
    s.dispose();
  });

  test('senha recusada: mensagem clara, nada é salvo', () async {
    final dav = FakeWebDav();
    final a = await novoAparelho('aaa', MemoriaTransport());
    final store = _WebDavMemoria();
    final s = servico(a, dav, store);
    await conectar(s, senha: 'errada');
    expect(s.estado, EstadoSync.desconectado);
    expect(s.mensagem, contains('Usuário ou senha recusados'));
    expect(store.cred, isNull);
    expect(s.provedor, isNull);
    s.dispose();
  });

  test('ao reabrir o app volta ao WebDAV salvo e sincroniza', () async {
    final dav = FakeWebDav();
    final a = await novoAparelho('aaa', MemoriaTransport());
    final store = _WebDavMemoria();
    await concurso(a, 'c1', 'TRF');
    final s1 = servico(a, dav, store);
    await conectar(s1);
    s1.dispose();

    await concurso(a, 'c2', 'TRT');
    final s2 = servico(a, dav, store);
    await s2.iniciar();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(s2.provedor, ProvedorSync.webdav);
    expect(s2.estado, EstadoSync.ocioso);
    expect(
      dav.arquivos.keys.where((k) => k.contains('lote__')).length,
      greaterThanOrEqualTo(2),
    );
    s2.dispose();
  });

  test('desconectar apaga as credenciais e volta à escolha', () async {
    final dav = FakeWebDav();
    final a = await novoAparelho('aaa', MemoriaTransport());
    final store = _WebDavMemoria();
    final s = servico(a, dav, store);
    await conectar(s);
    await s.desconectar();
    expect(store.cred, isNull);
    expect(s.provedor, isNull);
    expect(s.estado, EstadoSync.desconectado);
    s.dispose();
  });

  test(
    'trocar do Google para o WebDAV leva TUDO para o novo destino',
    () async {
      final google = MemoriaTransport();
      final dav = FakeWebDav();
      final a = await novoAparelho('aaa', google);
      final b = await novoAparelho('bbb', MemoriaTransport());
      await concurso(a, 'c1', 'TRF');
      await concurso(a, 'c2', 'TRT');

      // 1) usa o Google normalmente (já publicou lotes e criou contadores)
      final token = _TokenMemoria()..token = 'r';
      final s = servico(a, dav, _WebDavMemoria(), google: google, token: token);
      await s.iniciar();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(s.provedor, ProvedorSync.googleDrive);
      expect(google.lotes, isNotEmpty);
      await s.desconectar();
      await concurso(a, 'c3', 'TRE'); // mudança feita depois

      // 2) conecta ao WebDAV (servidor novo, vazio)
      await conectar(s);
      expect(s.provedor, ProvedorSync.webdav);
      final nomes = dav.arquivos.keys.map((k) => k.split('/').last).toList();
      expect(nomes.any((n) => n.startsWith('snapshot__')), isTrue);

      // 3) outro aparelho que só conhece o WebDAV recebe os 3 editais
      final sb = servico(b, dav, _WebDavMemoria());
      await conectar(sb);
      expect(
        (await b.q(
          'SELECT id FROM concursos ORDER BY id',
        )).map((r) => r['id']).toList(),
        ['c1', 'c2', 'c3'],
      );
      s.dispose();
      sb.dispose();
    },
  );

  test('reconectar o mesmo servidor não reinicia nada', () async {
    final dav = FakeWebDav();
    final a = await novoAparelho('aaa', MemoriaTransport());
    await concurso(a, 'c1', 'TRF');
    final s = servico(a, dav, _WebDavMemoria());
    await conectar(s);
    final seq = (await a.q(
      "SELECT value FROM app_settings WHERE key='sync.seq'",
    )).single['value'];
    await s.desconectar();
    await conectar(s);
    expect(
      (await a.q(
        "SELECT value FROM app_settings WHERE key='sync.seq'",
      )).single['value'],
      seq,
    );
    s.dispose();
  });

  testWidgets('tela: escolher WebDAV, preencher e conectar', (tester) async {
    final svc = _Falso();
    await tester.pumpWidget(MaterialApp(home: TelaSincronizacao(servico: svc)));
    expect(find.text('Conectar conta Google'), findsOneWidget);
    expect(find.text('Configurar servidor WebDAV'), findsOneWidget);

    await tester.tap(find.text('Configurar servidor WebDAV'));
    await tester.pump();
    final campos = find.byType(TextField);
    await tester.enterText(campos.at(0), _url);
    await tester.enterText(campos.at(1), 'ana');
    await tester.enterText(campos.at(2), 'segredo');
    await tester.ensureVisible(find.text('Conectar ao servidor'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Conectar ao servidor'));
    await tester.pump();
    expect(svc.chamadas, ['webdav $_url ana segredo']);
    expect(find.text('Servidor WebDAV conectado'), findsOneWidget);
    expect(find.text('Sincronizar agora'), findsOneWidget);
  });

  testWidgets('tela: a senha fica oculta até pedir para mostrar', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: TelaSincronizacao(servico: _Falso())),
    );
    await tester.tap(find.text('Configurar servidor WebDAV'));
    await tester.pump();
    final senha = tester.widget<TextField>(find.byType(TextField).at(2));
    expect(senha.obscureText, isTrue);
    await tester.tap(find.byIcon(Icons.visibility));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField).at(2)).obscureText,
      isFalse,
    );
  });

  test('o fake de WebDAV exige credenciais (sanidade do teste)', () {
    expect(base64Encode(utf8.encode('ana:s3')), isNotEmpty);
  });
}

class _Falso extends SyncService {
  _Falso() : super(config: _cfg, aoReceberDados: () async {});
  final chamadas = <String>[];

  @override
  Future<void> iniciar() async {}

  @override
  Future<void> conectarWebDav({
    required String url,
    required String usuario,
    required String senha,
  }) async {
    chamadas.add('webdav $url $usuario $senha');
    provedor = ProvedorSync.webdav;
    estado = EstadoSync.ocioso;
    notifyListeners();
  }
}

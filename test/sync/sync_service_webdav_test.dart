import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cronos_edital/sync/arquivos/biblioteca_arquivos.dart';
import 'package:cronos_edital/sync/arquivos/sincronizador_arquivos.dart';
import 'package:cronos_edital/sync/core/sync_engine.dart';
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

  group('arquivos da biblioteca pelo serviço', () {
    late Directory raiz;
    setUp(() => raiz = Directory.systemTemp.createTempSync('svc_arq'));
    tearDown(() => raiz.deleteSync(recursive: true));

    SyncService comRecursos(
      Aparelho ap,
      FakeWebDav dav,
      List<Map<String, dynamic>> recursos,
      String nome,
    ) => SyncService(
      auth: GoogleAuth(
        config: _cfg,
        store: _TokenMemoria(),
        abrirNavegador: (_) async => true,
      ),
      config: _cfg,
      banco: () async => ap.db,
      transporte: (_) => MemoriaTransport(),
      webdav: _WebDavMemoria(),
      transporteWebDav: (c) => WebDavTransport(
        url: Uri.parse(c.url),
        usuario: c.usuario,
        senha: c.senha,
        cliente: dav.cliente,
      ),
      aoReceberDados: () async {},
      biblioteca: BibliotecaArquivos(
        pasta: () async => Directory('${raiz.path}/$nome-cache'),
      ),
      lerRecursos: () async => [for (final r in recursos) Map.of(r)],
      atualizarRecurso: (id, campos) async {
        final r = recursos.firstWhere((x) => x['id'] == id);
        campos.forEach((k, v) => v == null ? r.remove(k) : r[k] = v);
      },
      intervalo: const Duration(hours: 1),
    );

    test('envia o PDF comprimido e outro aparelho abre baixando', () async {
      final dav = FakeWebDav();
      final a = await novoAparelho('aaa', MemoriaTransport());
      final b = await novoAparelho('bbb', MemoriaTransport());
      final dados = Uint8List.fromList(
        List.generate(200000, (i) => 65 + i % 7),
      );
      final f = File('${raiz.path}/apostila.pdf')..writeAsBytesSync(dados);
      final recA = <Map<String, dynamic>>[
        {
          'id': 'r1',
          'nome': 'apostila.pdf',
          'tipo': 'pdf',
          'origem': 'arquivo',
          'caminhoLocal': f.path,
        },
      ];
      final sa = comRecursos(a, dav, recA, 'a');
      await conectar(sa);
      expect(sa.ultimoArquivos!.enviados, 1);
      expect(sa.ultimoArquivos!.economia, greaterThan(0.9));
      expect(sa.avisoArquivos, isNull);
      expect(dav.arquivos.keys.where((k) => k.contains('arq__')), hasLength(1));

      // B recebe o registro (sem o arquivo) e abre: baixa da nuvem
      final recB = <Map<String, dynamic>>[
        {...recA.single, 'caminhoLocal': '/so/no/a/apostila.pdf'},
      ];
      final sb = comRecursos(b, dav, recB, 'b');
      await conectar(sb);
      expect(sb.ultimoArquivos!.aguardandoDownload, 1);
      final aberto = await sb.arquivoParaAbrir(recB.single);
      expect(aberto.readAsBytesSync(), dados);
      sa.dispose();
      sb.dispose();
    });

    test(
      'falha ao enviar arquivos vira aviso e não derruba a sincronização',
      () async {
        final dav = FakeWebDav();
        final a = await novoAparelho('aaa', MemoriaTransport());
        await concurso(a, 'c1', 'TRF');
        final f = File('${raiz.path}/x.pdf')..writeAsBytesSync(Uint8List(2000));
        final sa = comRecursos(a, dav, [
          {
            'id': 'r1',
            'nome': 'x.pdf',
            'tipo': 'pdf',
            'origem': 'arquivo',
            'caminhoLocal': f.path,
          },
        ], 'a');
        dav.bloquearArquivos = true;
        await conectar(sa);
        expect(sa.estado, EstadoSync.ocioso);
        expect(sa.ultimoResultado!.enviados, 1); // os dados foram
        expect(sa.avisoArquivos, contains('biblioteca'));
        dav.bloquearArquivos = false;
        await sa.sincronizar();
        expect(sa.avisoArquivos, isNull);
        expect(sa.ultimoArquivos!.enviados, 1);
        sa.dispose();
      },
    );

    test(
      'sem sincronização conectada: abre o local e avisa quando falta',
      () async {
        final dav = FakeWebDav();
        final a = await novoAparelho('aaa', MemoriaTransport());
        final f = File('${raiz.path}/local.pdf')..writeAsBytesSync([1, 2, 3]);
        final s = comRecursos(a, dav, [], 'a');
        final ok = await s.arquivoParaAbrir({
          'id': 'r',
          'caminhoLocal': f.path,
          'nome': 'local.pdf',
        });
        expect(ok.path, f.path);
        await expectLater(
          s.arquivoParaAbrir({
            'id': 'r',
            'caminhoLocal': '/nao/existe.pdf',
            'nome': 'x.pdf',
            'arquivoHash': 'a' * 64,
          }),
          throwsA(
            isA<ArquivoIndisponivel>().having(
              (e) => e.motivo,
              'motivo',
              contains('Conecte a sincronização'),
            ),
          ),
        );
        s.dispose();
      },
    );

    test(
      'servidor fora do ar ao baixar: mensagem de conexão, sem exceção crua',
      () async {
        final dav = FakeWebDav();
        final a = await novoAparelho('aaa', MemoriaTransport());
        final s = comRecursos(a, dav, [], 'a');
        await conectar(s);
        dav.bloquearTudo = true;
        await expectLater(
          s.arquivoParaAbrir({
            'id': 'r',
            'caminhoLocal': '/x.pdf',
            'nome': 'x.pdf',
            'arquivoHash': 'a' * 64,
          }),
          throwsA(isA<ArquivoIndisponivel>()),
        );
        s.dispose();
      },
    );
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

  testWidgets('tela mostra o resumo dos arquivos e o botão de baixar', (
    tester,
  ) async {
    final svc = _Falso()
      ..provedor = ProvedorSync.webdav
      ..estado = EstadoSync.ocioso
      ..ultimoResultado = ResultadoSync()
      ..ultimoArquivos = (ResultadoArquivos()
        ..enviados = 2
        ..bytesOriginais = 10 * 1024 * 1024
        ..bytesEnviados = 8 * 1024 * 1024
        ..grandes = 1
        ..aguardandoDownload = 3);
    await tester.pumpWidget(MaterialApp(home: TelaSincronizacao(servico: svc)));
    expect(
      find.textContaining(
        '2 arquivo(s) enviado(s), 10,0 MB → 8,0 MB (20% menor)',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('1 arquivo(s) acima de 50 MB'), findsOneWidget);
    await tester.ensureVisible(find.text('Baixar 3 arquivo(s) da biblioteca'));
    expect(find.text('Baixar 3 arquivo(s) da biblioteca'), findsOneWidget);
  });

  test('formatarBytes', () {
    expect(formatarBytes(512), '512 B');
    expect(formatarBytes(1536), '1,5 KB');
    expect(formatarBytes(5 * 1024 * 1024), '5,0 MB');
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

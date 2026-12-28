import 'dart:typed_data';

import 'package:cronos_edital/sync/drive/google_auth.dart';
import 'package:cronos_edital/sync/sync_service.dart';
import 'package:cronos_edital/telas/tela_sincronizacao.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support.dart';

class _Store implements TokenStore {
  String? token;
  @override
  Future<String?> lerRefreshToken() async => token;
  @override
  Future<void> salvarRefreshToken(String t) async => token = t;
  @override
  Future<void> apagar() async => token = null;
}

const _cfg = GoogleOAuthConfig(clientId: 'c', clientSecret: 's');

void main() {
  setUpAll(sqfliteFfiInit);

  Future<(SyncService, Aparelho, _Store)> montar(
    MemoriaTransport t, {
    bool conectado = true,
    GoogleOAuthConfig config = _cfg,
    int? recebidos,
  }) async {
    final ap = await novoAparelho('x', t);
    final store = _Store()..token = conectado ? 'r' : null;
    final auth = GoogleAuth(
      config: config,
      store: store,
      abrirNavegador: (_) async => true,
    );
    final svc = SyncService(
      auth: auth,
      config: config,
      banco: () async => ap.db,
      transporte: (_) => t,
      aoReceberDados: () async {},
      intervalo: const Duration(milliseconds: 50),
    );
    return (svc, ap, store);
  }

  test(
    'sem credenciais do Google o serviço oferece só o WebDAV e não sincroniza',
    () async {
      final (svc, _, _) = await montar(
        MemoriaTransport(),
        config: const GoogleOAuthConfig(clientId: '', clientSecret: ''),
      );
      await svc.iniciar();
      expect(svc.googleDisponivel, isFalse);
      expect(svc.provedor, isNull);
      expect(svc.estado, EstadoSync.desconectado);
      await svc.sincronizar();
      expect(svc.estado, EstadoSync.desconectado);
    },
  );

  test(
    'conectado: sincroniza ao iniciar e depois quando há alteração pendente',
    () async {
      final t = MemoriaTransport();
      final (svc, ap, _) = await montar(t);
      await ap.db.insert('concursos', {
        'id': 'c1',
        'nome': 'TRF',
        'updatedAt': 'x',
      });
      await svc.iniciar();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(svc.estado, EstadoSync.ocioso);
      expect(svc.ultimoSync, isNotNull);
      expect(t.lotes, hasLength(1));
      final seqAntes = t.lotes.values.single.length;

      await ap.db.insert('concursos', {
        'id': 'c2',
        'nome': 'TRT',
        'updatedAt': 'x',
      });
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(t.lotes.values.single.length, greaterThan(seqAntes));
      svc.dispose();
    },
  );

  test(
    'dados de outro aparelho disparam o aviso e o recarregamento do cache',
    () async {
      final t = MemoriaTransport();
      final outro = await novoAparelho('y', t);
      await outro.db.insert('concursos', {
        'id': 'c9',
        'nome': 'Remoto',
        'updatedAt': 'x',
      });
      await outro.sync();

      final ap = await novoAparelho('x', t);
      var recarregou = 0;
      final svc = SyncService(
        auth: GoogleAuth(
          config: _cfg,
          store: _Store()..token = 'r',
          abrirNavegador: (_) async => true,
        ),
        config: _cfg,
        banco: () async => ap.db,
        transporte: (_) => t,
        aoReceberDados: () async => recarregou++,
        intervalo: const Duration(hours: 1),
      );
      await svc.iniciar();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(recarregou, 1);
      expect(svc.dadosRecebidos.value, 1);
      expect(
        (await ap.q('SELECT nome FROM concursos')).single['nome'],
        'Remoto',
      );
      svc.dispose();
    },
  );

  test('lote inválido vira erro legível e não altera o banco', () async {
    final t = MemoriaTransport();
    t.lotes['y'] = {
      1: Uint8List.fromList([1, 2, 3]),
    };
    final (svc, ap, _) = await montar(t);
    await svc.iniciar();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(svc.estado, EstadoSync.erro);
    expect(svc.mensagem, contains('não foram alterados'));
    expect((await ap.q('SELECT COUNT(*) n FROM concursos')).single['n'], 0);
    svc.dispose();
  });

  testWidgets('tela: desconectado -> conectar -> sincronizar -> desconectar', (
    tester,
  ) async {
    final svc = _Falso(
      const GoogleOAuthConfig(clientId: 'c', clientSecret: 's'),
    );
    await tester.pumpWidget(MaterialApp(home: TelaSincronizacao(servico: svc)));
    expect(find.text('Conectar conta Google'), findsOneWidget);
    expect(find.text('Sincronizar agora'), findsNothing);

    await tester.tap(find.text('Conectar conta Google'));
    await tester.pump();
    expect(svc.chamadas, ['conectar']);
    expect(find.text('Sincronizar agora'), findsOneWidget);

    await tester.tap(find.text('Sincronizar agora'));
    await tester.pump();
    expect(svc.chamadas, ['conectar', 'sincronizar']);

    await tester.tap(find.text('Desconectar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.widgetWithText(FilledButton, 'Desconectar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(svc.chamadas.last, 'desconectar');
    expect(find.text('Conectar conta Google'), findsOneWidget);
  });

  testWidgets('tela sem credenciais explica que não está disponível', (
    tester,
  ) async {
    final svc = _Falso(const GoogleOAuthConfig(clientId: '', clientSecret: ''))
      ..estado = EstadoSync.naoConfigurado;
    await tester.pumpWidget(MaterialApp(home: TelaSincronizacao(servico: svc)));
    expect(find.textContaining('sem as credenciais'), findsOneWidget);
    expect(find.text('Conectar conta Google'), findsNothing);
  });

  testWidgets('tela mostra a mensagem de erro', (tester) async {
    final svc = _Falso(_cfg)
      ..estado = EstadoSync.erro
      ..mensagem = 'Sem conexão. Tentaremos de novo.';
    await tester.pumpWidget(MaterialApp(home: TelaSincronizacao(servico: svc)));
    expect(find.text('Sem conexão. Tentaremos de novo.'), findsOneWidget);
  });
}

class _Falso extends SyncService {
  _Falso(GoogleOAuthConfig c) : super(config: c, aoReceberDados: () async {});
  final chamadas = <String>[];

  @override
  Future<void> iniciar() async {}

  @override
  Future<void> conectar() async {
    chamadas.add('conectar');
    estado = EstadoSync.ocioso;
    notifyListeners();
  }

  @override
  Future<void> sincronizar({bool completo = true}) async =>
      chamadas.add('sincronizar');

  @override
  Future<void> desconectar() async {
    chamadas.add('desconectar');
    estado = EstadoSync.desconectado;
    notifyListeners();
  }
}

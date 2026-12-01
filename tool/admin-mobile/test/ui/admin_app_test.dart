import 'package:admin_mobile/data/remembered_login_store.dart';
import 'package:admin_mobile/domain/admin_repository.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:admin_mobile/domain/models.dart';
import 'package:admin_mobile/ui/admin_app.dart';
import 'package:admin_mobile/ui/admin_view_model.dart';
import 'package:admin_mobile/ui/users_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'remembering saves only successful admin login and restores on logout',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final store = RememberedLoginStore(const FlutterSecureStorage());
      final viewModel = AdminViewModel(
        _AppRepository(
          loginUser: const AdminUser(
            id: 1,
            nome: 'Admin',
            email: 'admin@example.com',
            papel: 'ADMIN',
            ativo: true,
          ),
        ),
      );
      await tester.pumpWidget(
        AdminApp(viewModel: viewModel, rememberedLoginStore: store),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'admin@example.com',
      );
      await tester.enterText(find.byType(TextFormField).at(1), 'segredo');
      await tester.tap(find.text('Lembrar-me'));
      await tester.tap(find.text('Entrar'));
      await tester.pumpAndSettle();
      expect((await store.read())?.password, 'segredo');
      await viewModel.logout();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).at(0))
            .controller
            ?.text,
        'admin@example.com',
      );
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).at(1))
            .controller
            ?.text,
        'segredo',
      );
      await tester.tap(find.text('Lembrar-me'));
      await tester.pumpAndSettle();
      expect(await store.read(), isNull);
    },
  );

  testWidgets('failed login does not save credentials', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final store = RememberedLoginStore(const FlutterSecureStorage());
    await tester.pumpWidget(
      AdminApp(
        viewModel: AdminViewModel(_AppRepository()),
        rememberedLoginStore: store,
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'admin@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'errada');
    await tester.tap(find.text('Lembrar-me'));
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(await store.read(), isNull);
  });

  testWidgets('shows administrative login when there is no session', (
    tester,
  ) async {
    final viewModel = AdminViewModel(_AppRepository());

    await tester.pumpWidget(AdminApp(viewModel: viewModel));
    await tester.pumpAndSettle();

    expect(find.text('Entrar na administração'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.textContaining('endpoint', findRichText: true), findsNothing);
  });

  testWidgets(
    'shows Users, Fila, Premium and Settings after an administrative session',
    (tester) async {
      final viewModel = AdminViewModel(
        _AppRepository(
          session: const AdminUser(
            id: 1,
            nome: 'Admin',
            email: 'admin@example.com',
            papel: 'ADMIN',
            ativo: true,
          ),
        ),
      );

      await tester.pumpWidget(AdminApp(viewModel: viewModel));
      await tester.pumpAndSettle();

      expect(find.text('Usuários'), findsWidgets);
      expect(find.text('Fila'), findsOneWidget);
      expect(find.text('Premium'), findsOneWidget);
      expect(find.text('Configurações'), findsOneWidget);
      expect(find.textContaining('endpoint', findRichText: true), findsNothing);
    },
  );

  testWidgets('offers only settings that have an effect', (tester) async {
    final viewModel = AdminViewModel(
      _AppRepository(
        session: const AdminUser(
          id: 1,
          nome: 'Admin',
          email: 'admin@example.com',
          papel: 'ADMIN',
          ativo: true,
        ),
      ),
    );

    await tester.pumpWidget(AdminApp(viewModel: viewModel));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Configurações'));
    await tester.pumpAndSettle();

    expect(find.text('Duração da sessão (horas)'), findsOneWidget);
    expect(find.text('Planos ativos'), findsNothing);
    expect(find.text('Modo de manutenção'), findsNothing);
  });

  testWidgets('keeps user registration collapsed until requested', (
    tester,
  ) async {
    final viewModel = AdminViewModel(_AppRepository());

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: UsersPage(viewModel: viewModel)),
      ),
    );

    expect(find.byType(TextFormField), findsNothing);
    await tester.tap(find.text('Cadastrar usuário'));
    await tester.pumpAndSettle();

    expect(find.byType(TextFormField), findsNWidgets(4));
  });

  testWidgets('renews a license and replaces a device', (tester) async {
    final repository = _AppRepository();
    final viewModel = AdminViewModel(
      _LicensedRepository(repository.renovadas, repository.trocas),
    );
    await viewModel.loadUsers();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: viewModel,
            builder: (_, _) => UsersPage(viewModel: viewModel),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Renovar licença'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Renovar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trocar dispositivo'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'curto');
    await tester.tap(find.text('Trocar'));
    await tester.pumpAndSettle();
    expect(find.text('O código tem 22 caracteres.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'b' * 22);
    await tester.tap(find.text('Trocar'));
    await tester.pumpAndSettle();

    expect(repository.renovadas, [3]);
    expect(repository.trocas, [(3, 'B' * 22)]);
  });

  testWidgets('keeps edital delivery in the Premium flow', (tester) async {
    final viewModel = AdminViewModel(
      _AppRepository(
        users: const <AdminUser>[
          AdminUser(
            id: 1,
            nome: 'Assinante',
            email: 'assinante@example.com',
            ativo: true,
          ),
        ],
      ),
    );
    await viewModel.loadUsers();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: UsersPage(viewModel: viewModel)),
      ),
    );

    expect(find.text('Notificar edital'), findsNothing);
  });
}

class _AppRepository implements AdminRepository {
  final renovadas = <int>[];
  final trocas = <(int, String)>[];

  @override
  Future<Map<String, Object?>?> renovarLicenca(int id) async {
    renovadas.add(id);
    return null;
  }

  @override
  Future<void> trocarDispositivo(int id, {required String deviceCode}) async {
    trocas.add((id, deviceCode));
  }

  _AppRepository({
    this.session,
    this.loginUser,
    this.users = const <AdminUser>[],
  });

  final AdminUser? session;
  final AdminUser? loginUser;
  final List<AdminUser> users;

  @override
  Future<void> ativarUsuario(int id, {required bool ativo}) async {}

  @override
  Future<AdminUser?> atualizarUsuario(
    int id, {
    String? nome,
    String? email,
    String? senha,
    int? planoDias,
    bool? ativo,
  }) async => null;

  @override
  Future<AdminUser?> criarUsuario({
    required String nome,
    required String email,
    required String senha,
    required int? planoDias,
  }) async => null;

  @override
  Future<void> excluirEdital(String id) async {}

  @override
  Future<Map<String, Object?>?> enviarNotificacaoEdital(
    int id, {
    required String editalId,
  }) async => null;

  @override
  Future<Map<String, Object?>> gravarConfiguracoes(
    Map<String, Object?> values,
  ) async => values;

  @override
  Future<Map<String, Object?>?> liberarDispositivo(int id) async => null;

  @override
  Future<Map<String, Object?>> lerConfiguracoes() async => <String, Object?>{};

  @override
  Future<List<Map<String, Object?>>> listarEditais() async =>
      <Map<String, Object?>>[];

  @override
  Future<List<Map<String, Object?>>> listarEditaisPremium() async =>
      <Map<String, Object?>>[];

  @override
  Future<List<AdminUser>> listarUsuarios() async => users;

  @override
  Future<AdminUser?> login({
    required String email,
    required String senha,
  }) async => loginUser ?? session;

  @override
  Future<void> logout() async {}

  @override
  Future<Map<String, Object?>?> salvarEdital(
    Map<String, Object?> edital,
  ) async => edital;

  @override
  Future<Map<String, Object?>?> editarEdital(
    String id,
    Map<String, Object?> edital,
  ) async => edital;

  @override
  Future<AdminUser?> verificarSessao() async => session;

  @override
  Future<List<Map<String, Object?>>> listarCandidatosEdital() async =>
      <Map<String, Object?>>[];

  @override
  Future<void> aprovarCandidatoEdital(
    int id, {
    required String titulo,
    required String orgao,
  }) async {}

  @override
  Future<void> rejeitarCandidatoEdital(int id) async {}
}

class _LicensedRepository extends _AppRepository {
  _LicensedRepository(this.renewals, this.swaps);

  final List<int> renewals;
  final List<(int, String)> swaps;

  @override
  Future<List<AdminUser>> listarUsuarios() async => const <AdminUser>[
    AdminUser(
      id: 3,
      nome: 'Pessoa',
      email: 'p@example.com',
      ativo: true,
      liberado: true,
    ),
  ];

  @override
  Future<Map<String, Object?>?> renovarLicenca(int id) async {
    renewals.add(id);
    return null;
  }

  @override
  Future<void> trocarDispositivo(int id, {required String deviceCode}) async {
    swaps.add((id, deviceCode));
  }
}

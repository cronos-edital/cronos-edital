import 'package:admin_mobile/domain/admin_repository.dart';
import 'package:admin_mobile/domain/models.dart';
import 'package:admin_mobile/ui/admin_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeAdminRepository repository;
  late AdminViewModel viewModel;

  setUp(() {
    repository = FakeAdminRepository();
    viewModel = AdminViewModel(repository);
  });

  test('initializes without a session at the login state', () async {
    await viewModel.initialize();

    expect(viewModel.state.status, AdminSessionStatus.unauthenticated);
    expect(viewModel.state.user, isNull);
  });

  test('logs in an administrator and loads administrative data', () async {
    final admin = AdminUser(
      id: 1,
      nome: 'Admin',
      email: 'admin@example.com',
      papel: 'ADMIN',
      ativo: true,
    );
    repository.loginResult = admin;
    repository.users = <AdminUser>[admin];
    repository.settings = <String, Object?>{'nomeSite': 'Cronos Edital'};
    repository.editais = <Map<String, Object?>>[
      <String, Object?>{'id': 'edital-1', 'titulo': 'Edital 1'},
    ];

    await viewModel.login(email: 'admin@example.com', senha: 'senha');

    expect(viewModel.state.status, AdminSessionStatus.authenticated);
    expect(viewModel.state.user, admin);
    expect(viewModel.state.users, <AdminUser>[admin]);
    expect(viewModel.state.settings['nomeSite'], 'Cronos Edital');
    expect(viewModel.state.editais.single['id'], 'edital-1');
  });

  test(
    'returns to login when an authenticated operation receives 401',
    () async {
      repository.sessionResult = const AdminUser(
        id: 1,
        nome: 'Admin',
        email: 'admin@example.com',
        papel: 'ADMIN',
        ativo: true,
      );
      await viewModel.initialize();
      repository.usersError = const SessaoInvalida();

      await viewModel.loadUsers();

      expect(viewModel.state.status, AdminSessionStatus.unauthenticated);
      expect(viewModel.state.user, isNull);
    },
  );

  test('shows only the generic access-denied message on 403', () async {
    repository.usersError = const AcessoNegado();

    await viewModel.loadUsers();

    expect(viewModel.state.errorMessage, 'Acesso negado.');
    expect(viewModel.state.errorMessage, isNot(contains('remoto')));
  });

  test('logs out and clears the signed-in state', () async {
    repository.sessionResult = const AdminUser(
      id: 1,
      nome: 'Admin',
      email: 'admin@example.com',
      papel: 'ADMIN',
      ativo: true,
    );
    await viewModel.initialize();

    await viewModel.logout();

    expect(repository.logoutCalls, 1);
    expect(viewModel.state.status, AdminSessionStatus.unauthenticated);
    expect(viewModel.state.user, isNull);
  });

  test('refreshes users and editais after successful mutations', () async {
    repository.users = <AdminUser>[
      const AdminUser(
        id: 1,
        nome: 'Ana',
        email: 'ana@example.com',
        ativo: true,
      ),
    ];
    repository.editais = <Map<String, Object?>>[
      <String, Object?>{'id': 'edital-1', 'titulo': 'Edital 1'},
    ];
    await viewModel.loadUsers();
    await viewModel.loadEditais();

    await viewModel.criarUsuario(
      nome: 'Bia',
      email: 'bia@example.com',
      senha: 'senha',
      planoDias: 30,
    );
    await viewModel.atualizarUsuario(
      1,
      nome: 'Ana Atualizada',
      planoDias: 30,
      ativo: false,
    );
    await viewModel.ativarUsuario(1, ativo: true);
    await viewModel.liberarDispositivo(1);
    await viewModel.enviarNotificacaoEdital(1, editalId: 'edital-1');
    await viewModel.salvarEdital(<String, Object?>{
      'id': 'edital-2',
      'titulo': 'Edital 2',
    });
    await viewModel.excluirEdital('edital-1');

    expect(viewModel.state.users.map((user) => user.nome), contains('Bia'));
    expect(viewModel.state.users.first.ativo, isTrue);
    expect(
      viewModel.state.editais.map((edital) => edital['id']),
      contains('edital-2'),
    );
    expect(
      viewModel.state.editais.map((edital) => edital['id']),
      isNot(contains('edital-1')),
    );
    expect(repository.releaseCalls, 1);
    expect(repository.notificationCalls, 1);
  });

  test('shows invalid credentials when login is refused', () async {
    await viewModel.login(email: 'admin@example.com', senha: 'errada');

    expect(viewModel.state.status, isNot(AdminSessionStatus.authenticated));
    expect(viewModel.state.errorMessage, 'Credenciais inválidas.');
  });

  test('refuses a subscriber login and ends its server session', () async {
    repository.loginResult = const AdminUser(
      id: 9,
      nome: 'Assinante',
      email: 'assinante@example.com',
      ativo: true,
      papel: 'USUARIO',
    );

    await viewModel.login(email: 'assinante@example.com', senha: 'senha');

    expect(viewModel.state.status, AdminSessionStatus.unauthenticated);
    expect(viewModel.state.user, isNull);
    expect(
      viewModel.state.errorMessage,
      'Esta conta não tem acesso administrativo.',
    );
    expect(repository.logoutCalls, 1);
    expect(repository.listCalls, 0);
  });

  test('refuses a stored subscriber session on startup', () async {
    repository.sessionResult = const AdminUser(
      id: 9,
      nome: 'Assinante',
      email: 'assinante@example.com',
      ativo: true,
      papel: 'USUARIO',
    );

    await viewModel.initialize();

    expect(viewModel.state.status, AdminSessionStatus.unauthenticated);
    expect(repository.logoutCalls, 1);
  });

  test(
    'leaves the loading screen when startup cannot reach the server',
    () async {
      repository.sessionError = const FalhaAdministrativa();

      await viewModel.initialize();

      expect(viewModel.state.status, AdminSessionStatus.unauthenticated);
      expect(viewModel.state.errorMessage, isNotNull);
    },
  );

  test('shows the server validation message', () async {
    repository.usersError = const FalhaAdministrativa('Plano inválido.');

    await viewModel.loadUsers();

    expect(viewModel.state.errorMessage, 'Plano inválido.');
  });

  test('falls back to the generic message without server text', () async {
    repository.usersError = const FalhaAdministrativa();

    await viewModel.loadUsers();

    expect(
      viewModel.state.errorMessage,
      'Não foi possível concluir a operação.',
    );
  });
}

class FakeAdminRepository implements AdminRepository {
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

  Object? sessionError;
  int listCalls = 0;
  AdminUser? loginResult;
  AdminUser? sessionResult;
  List<AdminUser> users = <AdminUser>[];
  Map<String, Object?> settings = <String, Object?>{};
  List<Map<String, Object?>> editais = <Map<String, Object?>>[];
  List<Map<String, Object?>> premiumEditais = <Map<String, Object?>>[];
  Object? usersError;
  int logoutCalls = 0;
  int releaseCalls = 0;
  int notificationCalls = 0;
  List<Map<String, Object?>> candidatosEdital = <Map<String, Object?>>[];
  final candidatosAprovados = <(int, String, String)>[];
  final candidatosRejeitados = <int>[];

  @override
  Future<void> ativarUsuario(int id, {required bool ativo}) async {
    users = users
        .map(
          (user) => user.id == id
              ? AdminUser(
                  id: user.id,
                  nome: user.nome,
                  email: user.email,
                  ativo: ativo,
                )
              : user,
        )
        .toList();
  }

  @override
  Future<AdminUser?> atualizarUsuario(
    int id, {
    String? nome,
    String? email,
    String? senha,
    int? planoDias,
    bool? ativo,
  }) async {
    final index = users.indexWhere((user) => user.id == id);
    if (index < 0) return null;
    final previous = users[index];
    final updated = AdminUser(
      id: id,
      nome: nome ?? previous.nome,
      email: email ?? previous.email,
      ativo: ativo ?? previous.ativo,
    );
    users[index] = updated;
    return updated;
  }

  @override
  Future<AdminUser?> criarUsuario({
    required String nome,
    required String email,
    required String senha,
    required int? planoDias,
  }) async {
    final user = AdminUser(
      id: users.length + 1,
      nome: nome,
      email: email,
      ativo: true,
    );
    users = <AdminUser>[...users, user];
    return user;
  }

  @override
  Future<void> excluirEdital(String id) async {
    editais = editais.where((edital) => edital['id'] != id).toList();
  }

  @override
  Future<Map<String, Object?>?> enviarNotificacaoEdital(
    int id, {
    required String editalId,
  }) async {
    notificationCalls++;
    return <String, Object?>{'ok': true};
  }

  @override
  Future<Map<String, Object?>> gravarConfiguracoes(
    Map<String, Object?> values,
  ) async {
    settings = Map<String, Object?>.from(values);
    return settings;
  }

  @override
  Future<Map<String, Object?>?> liberarDispositivo(int id) async {
    releaseCalls++;
    return <String, Object?>{'ok': true};
  }

  @override
  Future<Map<String, Object?>> lerConfiguracoes() async => settings;

  @override
  Future<List<Map<String, Object?>>> listarEditais() async => editais;

  @override
  Future<List<Map<String, Object?>>> listarEditaisPremium() async =>
      premiumEditais;

  @override
  Future<List<AdminUser>> listarUsuarios() async {
    listCalls++;
    if (usersError != null) throw usersError!;
    return users;
  }

  @override
  Future<AdminUser?> login({
    required String email,
    required String senha,
  }) async => loginResult;

  @override
  Future<void> logout() async {
    logoutCalls++;
  }

  @override
  Future<Map<String, Object?>?> salvarEdital(
    Map<String, Object?> edital,
  ) async {
    editais = <Map<String, Object?>>[...editais, edital];
    return edital;
  }

  int editarEditalCalls = 0;

  @override
  Future<Map<String, Object?>?> editarEdital(
    String id,
    Map<String, Object?> edital,
  ) async {
    editarEditalCalls++;
    editais = <Map<String, Object?>>[
      for (final e in editais)
        if (e['id'] == id) {...e, ...edital} else e,
    ];
    return edital;
  }

  @override
  Future<AdminUser?> verificarSessao() async {
    if (sessionError != null) throw sessionError!;
    return sessionResult;
  }

  @override
  Future<List<Map<String, Object?>>> listarCandidatosEdital() async =>
      candidatosEdital;

  @override
  Future<void> aprovarCandidatoEdital(
    int id, {
    required String titulo,
    required String orgao,
  }) async {
    candidatosAprovados.add((id, titulo, orgao));
    candidatosEdital = candidatosEdital
        .where((candidato) => candidato['id'] != id)
        .toList();
  }

  @override
  Future<void> rejeitarCandidatoEdital(int id) async {
    candidatosRejeitados.add(id);
    candidatosEdital = candidatosEdital
        .where((candidato) => candidato['id'] != id)
        .toList();
  }
}

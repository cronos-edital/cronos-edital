import 'package:admin_mobile/domain/admin_repository.dart';
import 'package:admin_mobile/domain/models.dart';
import 'package:admin_mobile/ui/admin_view_model.dart';
import 'package:admin_mobile/ui/users_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<_EditRepository> openEditor(
    WidgetTester tester, {
    int? planoDias,
  }) async {
    final repository = _EditRepository(
      AdminUser(
        id: 7,
        nome: 'Ana',
        email: 'ana@example.com',
        ativo: true,
        papel: 'USUARIO',
        planoDias: planoDias,
      ),
    );
    final viewModel = AdminViewModel(repository);
    await viewModel.loadUsers();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: UsersPage(viewModel: viewModel)),
      ),
    );
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    return repository;
  }

  testWidgets('resends the current plan when only the name changes', (
    tester,
  ) async {
    final repository = await openEditor(tester, planoDias: 90);

    expect(find.text('90 dias'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Ana'), 'Ana Maria');
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();

    expect(repository.updates.single, <String, Object?>{
      'nome': 'Ana Maria',
      'planoDias': 90,
    });
    // Fechar o diálogo não pode usar controladores já descartados.
    expect(tester.takeException(), isNull);
    expect(find.text('Editar usuário'), findsNothing);
  });

  testWidgets('can move a subscriber to the lifetime plan', (tester) async {
    final repository = await openEditor(tester, planoDias: 30);

    await tester.tap(find.text('30 dias'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vitalício').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();

    expect(repository.updates.single, containsPair('planoDias', null));
  });

  testWidgets('keeps the dialog open and shows the server reason on error', (
    tester,
  ) async {
    final repository = await openEditor(tester);
    repository.updateError = const FalhaAdministrativa(
      'Já existe um usuário com este e-mail.',
    );

    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();

    expect(find.text('Editar usuário'), findsOneWidget);
    expect(find.text('Já existe um usuário com este e-mail.'), findsWidgets);
  });
}

class _EditRepository implements AdminRepository {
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

  _EditRepository(this.user);

  AdminUser user;
  Object? updateError;
  final updates = <Map<String, Object?>>[];

  @override
  Future<List<AdminUser>> listarUsuarios() async => <AdminUser>[user];

  @override
  Future<AdminUser?> atualizarUsuario(
    int id, {
    String? nome,
    String? email,
    String? senha,
    required int? planoDias,
    bool? ativo,
  }) async {
    if (updateError != null) throw updateError!;
    updates.add(<String, Object?>{'nome': nome, 'planoDias': planoDias});
    return user;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

import 'package:admin_mobile/domain/admin_repository.dart';
import 'package:admin_mobile/domain/models.dart';
import 'package:admin_mobile/ui/admin_view_model.dart';
import 'package:admin_mobile/ui/premium_editais_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'shows premium editais and only eligible recipients for delivery',
    (tester) async {
      final repository = _PremiumRepository();
      final viewModel = AdminViewModel(repository);
      await viewModel.loadUsers();
      await viewModel.loadPremiumEditais();

      await tester.pumpWidget(
        MaterialApp(home: PremiumEditaisPage(viewModel: viewModel)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Analista de Sistemas'), findsOneWidget);
      expect(find.text('Enviar para assinante'), findsOneWidget);

      await tester.tap(find.text('Enviar para assinante'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();

      expect(find.textContaining('Ana · ana@example.com'), findsOneWidget);
      expect(find.textContaining('Bia · bia@example.com'), findsNothing);
    },
  );
}

class _PremiumRepository implements AdminRepository {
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

  final users = <AdminUser>[
    AdminUser(
      id: 1,
      nome: 'Ana',
      email: 'ana@example.com',
      ativo: true,
      liberado: true,
      licencaAtiva: true,
      validoAte: DateTime(2030),
    ),
    AdminUser(
      id: 2,
      nome: 'Bia',
      email: 'bia@example.com',
      ativo: true,
      liberado: false,
      licencaAtiva: true,
      validoAte: DateTime(2030),
    ),
  ];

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
  }) async => <String, Object?>{'ok': true};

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
      <Map<String, Object?>>[
        <String, Object?>{
          'id': 'analista-de-sistemas',
          'titulo': 'Analista de Sistemas',
          'orgao': 'Tribunal',
          'premium': true,
        },
      ];

  @override
  Future<List<AdminUser>> listarUsuarios() async => users;

  @override
  Future<AdminUser?> login({
    required String email,
    required String senha,
  }) async => null;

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
  Future<AdminUser?> verificarSessao() async => null;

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

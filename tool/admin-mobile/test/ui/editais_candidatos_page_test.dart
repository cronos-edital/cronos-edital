import 'package:admin_mobile/domain/admin_repository.dart';
import 'package:admin_mobile/domain/models.dart';
import 'package:admin_mobile/ui/admin_view_model.dart';
import 'package:admin_mobile/ui/editais_candidatos_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('lists pending candidatos and approves one with edited title', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repository = _CandidatosRepository();
    final viewModel = AdminViewModel(repository);
    await viewModel.loadEditaisCandidatos();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: EditaisCandidatosPage(viewModel: viewModel)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('gran_cursos'), findsOneWidget);
    expect(find.text('Rejeitar'), findsOneWidget);
    expect(find.text('Aprovar'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Título final do edital'),
      'Concurso Sefaz MA ajustado',
    );
    await tester.ensureVisible(find.text('Aprovar'));
    await tester.tap(find.text('Aprovar'));
    await tester.pumpAndSettle();

    expect(repository.aprovados, hasLength(1));
    expect(repository.aprovados.single.$1, 9);
    expect(repository.aprovados.single.$2, 'Concurso Sefaz MA ajustado');
  });

  testWidgets('shows an empty state when there is nothing pending', (
    tester,
  ) async {
    final viewModel = AdminViewModel(_CandidatosRepository(candidatos: []));
    await viewModel.loadEditaisCandidatos();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: EditaisCandidatosPage(viewModel: viewModel)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nenhum candidato pendente no momento.'), findsOneWidget);
  });
}

class _CandidatosRepository implements AdminRepository {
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

  _CandidatosRepository({List<Map<String, Object?>>? candidatos})
    : candidatos =
          candidatos ??
          <Map<String, Object?>>[
            <String, Object?>{
              'id': 9,
              'titulo': 'Concurso Sefaz MA',
              'resumo': 'Edital previsto para o segundo semestre.',
              'fonte': 'gran_cursos',
              'link_fonte': 'https://blog.grancursosonline.com.br/x',
              'orgao': '',
            },
          ];

  final List<Map<String, Object?>> candidatos;
  final aprovados = <(int, String)>[];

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
  Future<List<AdminUser>> listarUsuarios() async => <AdminUser>[];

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
      candidatos;

  @override
  Future<void> aprovarCandidatoEdital(
    int id, {
    required String titulo,
    required String orgao,
  }) async {
    aprovados.add((id, titulo));
    candidatos.removeWhere((c) => c['id'] == id);
  }

  @override
  Future<void> rejeitarCandidatoEdital(int id) async {
    candidatos.removeWhere((c) => c['id'] == id);
  }
}

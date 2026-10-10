import 'package:admin_mobile/data/admin_repository_http.dart';
import 'package:admin_mobile/data/admin_transport.dart';
import 'package:admin_mobile/domain/admin_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'maps all administrative operations to their Vercel contracts',
    () async {
      final transport = RecordingTransport();
      final repository = AdminRepositoryHttp(transport);

      await repository.login(email: 'admin@example.com', senha: 'senha');
      await repository.verificarSessao();
      await repository.logout();
      await repository.listarUsuarios();
      await repository.criarUsuario(
        nome: 'Ana',
        email: 'ana@example.com',
        senha: 'segredo',
        planoDias: 30,
      );
      await repository.ativarUsuario(7, ativo: false);
      await repository.atualizarUsuario(7, nome: 'Ana Atualizada', ativo: true);
      await repository.liberarDispositivo(7);
      await repository.enviarNotificacaoEdital(7, editalId: 'edital-1');
      await repository.lerConfiguracoes();
      await repository.gravarConfiguracoes({'manutencao': false});
      await repository.listarEditais();
      await repository.listarEditaisPremium();
      await repository.salvarEdital({'id': 'edital-1', 'titulo': 'Edital'});
      await repository.excluirEdital('edital-1');

      expect(
        transport.calls.map((call) => '${call.method} ${call.path}'),
        <String>[
          'POST /api/login',
          'GET /api/me',
          'POST /api/logout',
          'GET /api/admin/usuarios',
          'POST /api/admin/usuarios',
          'PATCH /api/admin/usuarios/7',
          'PUT /api/admin/usuarios/7',
          'POST /api/admin/usuarios/7/liberar',
          'POST /api/admin/usuarios/7/notificacoes-editais',
          'GET /api/admin/configuracoes',
          'PUT /api/admin/configuracoes',
          'GET /api/admin/editais',
          'GET /api/meus-editais-premium',
          'POST /api/admin/editais',
          'DELETE /api/admin/editais/edital-1',
        ],
      );
      expect(transport.calls[5].body['ativo'], isFalse);
      expect(transport.calls[6].body['ativo'], isTrue);
      expect(transport.calls[8].body, <String, Object?>{
        'editalId': 'edital-1',
      });
    },
  );

  test(
    'maps unauthenticated and forbidden failures without remote text',
    () async {
      final unauthorized = AdminRepositoryHttp(
        RecordingTransport(
          error: const AdminTransportException(
            statusCode: 401,
            category: AdminErrorCategory.unauthenticated,
          ),
        ),
      );
      final forbidden = AdminRepositoryHttp(
        RecordingTransport(
          error: const AdminTransportException(
            statusCode: 403,
            category: AdminErrorCategory.forbidden,
          ),
        ),
      );

      await expectLater(
        unauthorized.listarUsuarios(),
        throwsA(isA<SessaoInvalida>()),
      );
      await expectLater(
        forbidden.listarUsuarios(),
        throwsA(isA<AcessoNegado>()),
      );
    },
  );
}

class Call {
  const Call(this.method, this.path, this.body);

  final String method;
  final String path;
  final Map<String, Object?> body;
}

class RecordingTransport implements AdminApiTransport {
  RecordingTransport({this.error});

  final AdminTransportException? error;
  final List<Call> calls = <Call>[];

  @override
  Future<AdminTransportResponse> send({
    required String method,
    required String path,
    Map<String, Object?>? body,
  }) async {
    if (error != null) throw error!;
    calls.add(Call(method, path, body ?? const <String, Object?>{}));
    return const AdminTransportResponse(
      statusCode: 200,
      body: <String, Object?>{},
    );
  }
}

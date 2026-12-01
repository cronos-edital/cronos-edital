import '../domain/admin_repository.dart';
import '../domain/models.dart';
import 'admin_transport.dart';

class AdminRepositoryHttp implements AdminRepository {
  AdminRepositoryHttp(this._transport);

  final AdminApiTransport _transport;

  @override
  Future<AdminUser?> login({
    required String email,
    required String senha,
  }) async {
    try {
      return _user(
        await _send('POST', '/api/login', {'email': email, 'senha': senha}),
      );
    } on SessaoInvalida {
      // No login, 401 é credencial errada, não sessão expirada.
      return null;
    }
  }

  @override
  Future<AdminUser?> verificarSessao() async =>
      _user(await _send('GET', '/api/me'));

  @override
  Future<void> logout() async {
    await _send('POST', '/api/logout');
  }

  @override
  Future<List<AdminUser>> listarUsuarios() async {
    final body = await _send('GET', '/api/admin/usuarios');
    return _list(body).map(AdminUser.fromJson).toList();
  }

  @override
  Future<AdminUser?> criarUsuario({
    required String nome,
    required String email,
    required String senha,
    required int? planoDias,
  }) async => _user(
    await _send('POST', '/api/admin/usuarios', {
      'nome': nome,
      'email': email,
      'senha': senha,
      'planoDias': planoDias,
    }),
  );

  @override
  Future<void> ativarUsuario(int id, {required bool ativo}) async {
    // O servidor só aceita PUT e altera apenas os campos enviados.
    await _send('PUT', '/api/admin/usuarios/$id', {'ativo': ativo});
  }

  @override
  Future<AdminUser?> atualizarUsuario(
    int id, {
    String? nome,
    String? email,
    String? senha,
    required int? planoDias,
    bool? ativo,
  }) async {
    final body = <String, Object?>{'planoDias': planoDias};
    if (nome != null) body['nome'] = nome;
    if (email != null) body['email'] = email;
    if (senha != null) body['senha'] = senha;
    if (ativo != null) body['ativo'] = ativo;
    return _user(await _send('PUT', '/api/admin/usuarios/$id', body));
  }

  @override
  Future<Map<String, Object?>?> liberarDispositivo(int id) =>
      _mapOrNull(_send('POST', '/api/admin/usuarios/$id/liberar'));

  @override
  Future<Map<String, Object?>?> renovarLicenca(int id) =>
      _mapOrNull(_send('POST', '/api/admin/usuarios/$id/renovar'));

  @override
  Future<void> trocarDispositivo(int id, {required String deviceCode}) async {
    await _send('PUT', '/api/admin/usuarios/$id/dispositivo', {
      'deviceCode': deviceCode,
    });
  }

  @override
  Future<Map<String, Object?>?> enviarNotificacaoEdital(
    int id, {
    required String editalId,
  }) => _mapOrNull(
    _send('POST', '/api/admin/usuarios/$id/notificacoes-editais', {
      'editalId': editalId,
    }),
  );

  @override
  Future<Map<String, Object?>> lerConfiguracoes() async =>
      _map(await _send('GET', '/api/admin/configuracoes'));

  @override
  Future<Map<String, Object?>> gravarConfiguracoes(
    Map<String, Object?> values,
  ) async => _map(await _send('PUT', '/api/admin/configuracoes', values));

  @override
  Future<List<Map<String, Object?>>> listarEditais() async =>
      _list(await _send('GET', '/api/admin/editais'));

  @override
  Future<List<Map<String, Object?>>> listarEditaisPremium() async =>
      _list(await _send('GET', '/api/meus-editais-premium'));

  @override
  Future<Map<String, Object?>?> salvarEdital(Map<String, Object?> edital) =>
      _mapOrNull(_send('POST', '/api/admin/editais', edital));

  @override
  Future<Map<String, Object?>?> editarEdital(
    String id,
    Map<String, Object?> edital,
  ) => _mapOrNull(_send('PUT', '/api/admin/editais/$id', edital));

  @override
  Future<void> excluirEdital(String id) async {
    await _send('DELETE', '/api/admin/editais/$id');
  }

  @override
  Future<List<Map<String, Object?>>> listarCandidatosEdital() async =>
      _list(await _send('GET', '/api/admin/editais-candidatos'));

  @override
  Future<void> aprovarCandidatoEdital(
    int id, {
    required String titulo,
    required String orgao,
  }) async {
    await _send('POST', '/api/admin/editais-candidatos/$id/aprovar', {
      'titulo': titulo,
      'orgao': orgao,
    });
  }

  @override
  Future<void> rejeitarCandidatoEdital(int id) async {
    await _send('POST', '/api/admin/editais-candidatos/$id/rejeitar');
  }

  Future<Object?> _send(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    try {
      return (await _transport.send(
        method: method,
        path: path,
        body: body,
      )).body;
    } on AdminTransportException catch (error) {
      switch (error.category) {
        case AdminErrorCategory.unauthenticated:
          throw const SessaoInvalida();
        case AdminErrorCategory.forbidden:
          throw const AcessoNegado();
        case AdminErrorCategory.remote || AdminErrorCategory.network:
          throw FalhaAdministrativa(error.message);
      }
    }
  }

  AdminUser? _user(Object? body) {
    final map = _asMap(body);
    if (map == null || map['autenticado'] == false) return null;
    return AdminUser.fromJson(map);
  }

  Future<Map<String, Object?>?> _mapOrNull(Future<Object?> body) async {
    return _asMap(await body);
  }

  Map<String, Object?>? _asMap(Object? body) =>
      body is Map ? Map<String, Object?>.from(body) : null;

  Map<String, Object?> _map(Object? body) =>
      body is Map ? Map<String, Object?>.from(body) : <String, Object?>{};

  List<Map<String, Object?>> _list(Object? body) => body is List
      ? body
            .whereType<Map>()
            .map((item) => Map<String, Object?>.from(item))
            .toList()
      : <Map<String, Object?>>[];
}

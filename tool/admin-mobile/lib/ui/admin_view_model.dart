import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../domain/admin_repository.dart';
import '../domain/models.dart';

enum AdminSessionStatus { loading, unauthenticated, authenticated }

@immutable
class AdminUiState {
  const AdminUiState({
    required this.status,
    this.user,
    this.users = const <AdminUser>[],
    this.settings = const <String, Object?>{},
    this.editais = const <Map<String, Object?>>[],
    this.editaisPremium = const <Map<String, Object?>>[],
    this.editaisCandidatos = const <Map<String, Object?>>[],
    this.errorMessage,
    this.noticeMessage,
  });

  final AdminSessionStatus status;
  final AdminUser? user;
  final List<AdminUser> users;
  final Map<String, Object?> settings;
  final List<Map<String, Object?>> editais;
  final List<Map<String, Object?>> editaisPremium;
  final List<Map<String, Object?>> editaisCandidatos;
  final String? errorMessage;
  final String? noticeMessage;

  AdminUiState copyWith({
    AdminSessionStatus? status,
    AdminUser? user,
    bool clearUser = false,
    List<AdminUser>? users,
    Map<String, Object?>? settings,
    List<Map<String, Object?>>? editais,
    List<Map<String, Object?>>? editaisPremium,
    List<Map<String, Object?>>? editaisCandidatos,
    String? errorMessage,
    bool clearError = false,
    String? noticeMessage,
    bool clearNotice = false,
  }) => AdminUiState(
    status: status ?? this.status,
    user: clearUser ? null : user ?? this.user,
    users: users ?? this.users,
    settings: settings ?? this.settings,
    editais: editais ?? this.editais,
    editaisPremium: editaisPremium ?? this.editaisPremium,
    editaisCandidatos: editaisCandidatos ?? this.editaisCandidatos,
    errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
    noticeMessage: clearNotice ? null : noticeMessage ?? this.noticeMessage,
  );
}

class AdminViewModel extends ChangeNotifier {
  AdminViewModel(this._repository);

  final AdminRepository _repository;
  AdminUiState _state = const AdminUiState(status: AdminSessionStatus.loading);

  AdminUiState get state => _state;

  Future<void> initialize() async {
    _set(_state.copyWith(status: AdminSessionStatus.loading, clearError: true));
    try {
      final user = await _repository.verificarSessao();
      if (user == null) {
        _resetToLogin();
        return;
      }
      if (!user.isAdmin) {
        await _rejectNonAdmin();
        return;
      }
      _set(
        _state.copyWith(status: AdminSessionStatus.authenticated, user: user),
      );
      await loadDashboard();
    } on Object catch (error) {
      _handle(error);
      // Sem isso, uma falha de rede na abertura deixa o app girando para
      // sempre: o erro fica no estado, mas a tela de carregamento não o mostra.
      if (_state.status == AdminSessionStatus.loading) {
        _set(_state.copyWith(status: AdminSessionStatus.unauthenticated));
      }
    }
  }

  Future<void> login({required String email, required String senha}) async {
    _set(_state.copyWith(clearError: true, clearNotice: true));
    try {
      final user = await _repository.login(email: email, senha: senha);
      if (user == null) {
        _set(
          _state.copyWith(
            errorMessage: 'Credenciais inválidas.',
            clearNotice: true,
          ),
        );
        return;
      }
      if (!user.isAdmin) {
        await _rejectNonAdmin();
        return;
      }
      _set(
        _state.copyWith(status: AdminSessionStatus.authenticated, user: user),
      );
      await loadDashboard();
    } on Object catch (error) {
      _handle(error);
    }
  }

  Future<void> logout() async {
    try {
      await _repository.logout();
    } on Object {
      // The local state must still be cleared if the server is unreachable.
    }
    _resetToLogin();
  }

  Future<void> loadDashboard() async {
    await loadUsers();
    if (_state.status != AdminSessionStatus.authenticated) return;
    await loadSettings();
    if (_state.status != AdminSessionStatus.authenticated) return;
    await loadEditais();
    if (_state.status != AdminSessionStatus.authenticated) return;
    await loadPremiumEditais();
    if (_state.status != AdminSessionStatus.authenticated) return;
    await loadEditaisCandidatos();
  }

  Future<void> loadUsers() async {
    try {
      final users = await _repository.listarUsuarios();
      _set(_state.copyWith(users: List.unmodifiable(users), clearError: true));
    } on Object catch (error) {
      _handle(error);
    }
  }

  Future<void> loadSettings() async {
    try {
      final settings = await _repository.lerConfiguracoes();
      _set(
        _state.copyWith(
          settings: UnmodifiableMapView(settings),
          clearError: true,
        ),
      );
    } on Object catch (error) {
      _handle(error);
    }
  }

  Future<void> loadEditais() async {
    try {
      final editais = await _repository.listarEditais();
      _set(
        _state.copyWith(editais: List.unmodifiable(editais), clearError: true),
      );
    } on Object catch (error) {
      _handle(error);
    }
  }

  Future<void> loadPremiumEditais() async {
    try {
      final editais = await _repository.listarEditaisPremium();
      _set(
        _state.copyWith(
          editaisPremium: List.unmodifiable(editais),
          clearError: true,
        ),
      );
    } on Object catch (error) {
      _handle(error);
    }
  }

  Future<void> criarUsuario({
    required String nome,
    required String email,
    required String senha,
    required int? planoDias,
  }) async {
    try {
      await _repository.criarUsuario(
        nome: nome,
        email: email,
        senha: senha,
        planoDias: planoDias,
      );
      await loadUsers();
      _notice('Usuário cadastrado.');
    } on Object catch (error) {
      _handle(error);
    }
  }

  Future<void> atualizarUsuario(
    int id, {
    String? nome,
    String? email,
    String? senha,
    required int? planoDias,
    bool? ativo,
  }) async {
    try {
      await _repository.atualizarUsuario(
        id,
        nome: nome,
        email: email,
        senha: senha,
        planoDias: planoDias,
        ativo: ativo,
      );
      await loadUsers();
      _notice('Usuário atualizado.');
    } on Object catch (error) {
      _handle(error);
    }
  }

  Future<void> ativarUsuario(int id, {required bool ativo}) async {
    try {
      await _repository.ativarUsuario(id, ativo: ativo);
      await loadUsers();
      _notice(ativo ? 'Usuário ativado.' : 'Usuário desativado.');
    } on Object catch (error) {
      _handle(error);
    }
  }

  Future<void> liberarDispositivo(int id) async {
    try {
      await _repository.liberarDispositivo(id);
      await loadUsers();
      _notice('Dispositivo liberado.');
    } on Object catch (error) {
      _handle(error);
    }
  }

  Future<void> renovarLicenca(int id) async {
    try {
      await _repository.renovarLicenca(id);
      await loadUsers();
      _notice('Licença renovada.');
    } on Object catch (error) {
      _handle(error);
    }
  }

  Future<void> trocarDispositivo(int id, {required String deviceCode}) async {
    try {
      await _repository.trocarDispositivo(id, deviceCode: deviceCode);
      await loadUsers();
      _notice('Dispositivo trocado. Libere para emitir o código novo.');
    } on Object catch (error) {
      _handle(error);
    }
  }

  Future<void> enviarNotificacaoEdital(
    int id, {
    required String editalId,
  }) async {
    try {
      await _repository.enviarNotificacaoEdital(id, editalId: editalId);
      _notice('Notificação enviada.');
    } on Object catch (error) {
      _handle(error);
    }
  }

  Future<void> salvarConfiguracoes(Map<String, Object?> values) async {
    try {
      final settings = await _repository.gravarConfiguracoes(values);
      _set(
        _state.copyWith(
          settings: UnmodifiableMapView(settings),
          clearError: true,
        ),
      );
      _notice('Configurações salvas.');
    } on Object catch (error) {
      _handle(error);
    }
  }

  Future<void> salvarEdital(Map<String, Object?> edital) async {
    try {
      await _repository.salvarEdital(edital);
      await loadEditais();
      _notice('Edital cadastrado.');
    } on Object catch (error) {
      _handle(error);
    }
  }

  Future<void> editarEdital(String id, Map<String, Object?> edital) async {
    try {
      await _repository.editarEdital(id, edital);
      await loadEditais();
      _notice('Edital atualizado.');
    } on Object catch (error) {
      _handle(error);
    }
  }

  Future<void> excluirEdital(String id) async {
    try {
      await _repository.excluirEdital(id);
      await loadEditais();
      _notice('Edital excluído.');
    } on Object catch (error) {
      _handle(error);
    }
  }

  Future<void> loadEditaisCandidatos() async {
    try {
      final candidatos = await _repository.listarCandidatosEdital();
      _set(
        _state.copyWith(
          editaisCandidatos: List.unmodifiable(candidatos),
          clearError: true,
        ),
      );
    } on Object catch (error) {
      _handle(error);
    }
  }

  Future<void> aprovarCandidatoEdital(
    int id, {
    required String titulo,
    required String orgao,
  }) async {
    try {
      await _repository.aprovarCandidatoEdital(
        id,
        titulo: titulo,
        orgao: orgao,
      );
      await loadEditaisCandidatos();
      _notice('Edital aprovado para o catálogo Premium.');
    } on Object catch (error) {
      _handle(error);
    }
  }

  Future<void> rejeitarCandidatoEdital(int id) async {
    try {
      await _repository.rejeitarCandidatoEdital(id);
      await loadEditaisCandidatos();
      _notice('Candidato rejeitado.');
    } on Object catch (error) {
      _handle(error);
    }
  }

  void clearFeedback() =>
      _set(_state.copyWith(clearError: true, clearNotice: true));

  void _handle(Object error) {
    if (error is SessaoInvalida) {
      _resetToLogin();
      return;
    }
    _set(
      _state.copyWith(
        errorMessage: switch (error) {
          AcessoNegado() => 'Acesso negado.',
          FalhaAdministrativa(:final String mensagem) => mensagem,
          _ => 'Não foi possível concluir a operação.',
        },
        clearNotice: true,
      ),
    );
  }

  /// A Vercel roda em modo `combined` e aceita login de assinante. A sessão
  /// criada é encerrada no servidor para não ficar um cookie válido guardado.
  Future<void> _rejectNonAdmin() async {
    try {
      await _repository.logout();
    } on Object {
      // Se o logout falhar, a sessão guardada continua sendo recusada aqui
      // na próxima abertura.
    }
    _set(
      const AdminUiState(
        status: AdminSessionStatus.unauthenticated,
        errorMessage: 'Esta conta não tem acesso administrativo.',
      ),
    );
  }

  void _notice(String message) =>
      _set(_state.copyWith(noticeMessage: message, clearError: true));

  void _resetToLogin() =>
      _set(const AdminUiState(status: AdminSessionStatus.unauthenticated));

  void _set(AdminUiState value) {
    _state = value;
    notifyListeners();
  }
}

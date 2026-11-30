import 'models.dart';

abstract interface class AdminRepository {
  Future<AdminUser?> login({required String email, required String senha});
  Future<AdminUser?> verificarSessao();
  Future<void> logout();
  Future<List<AdminUser>> listarUsuarios();
  Future<AdminUser?> criarUsuario({
    required String nome,
    required String email,
    required String senha,
    required int? planoDias,
  });
  Future<void> ativarUsuario(int id, {required bool ativo});

  /// O servidor sempre grava `planoDias` (ausente vira vitalício), por isso o
  /// plano é obrigatório aqui: quem edita só o nome reenvia o plano atual.
  Future<AdminUser?> atualizarUsuario(
    int id, {
    String? nome,
    String? email,
    String? senha,
    required int? planoDias,
    bool? ativo,
  });
  Future<Map<String, Object?>?> liberarDispositivo(int id);

  /// Emite um código novo para o dispositivo já liberado.
  Future<Map<String, Object?>?> renovarLicenca(int id);

  /// Vincula a conta a outro aparelho; a licença atual é desativada.
  Future<void> trocarDispositivo(int id, {required String deviceCode});
  Future<Map<String, Object?>?> enviarNotificacaoEdital(
    int id, {
    required String editalId,
  });
  Future<Map<String, Object?>> lerConfiguracoes();
  Future<Map<String, Object?>> gravarConfiguracoes(Map<String, Object?> values);
  Future<List<Map<String, Object?>>> listarEditais();
  Future<List<Map<String, Object?>>> listarEditaisPremium();
  Future<Map<String, Object?>?> salvarEdital(Map<String, Object?> edital);

  /// Edita um edital já cadastrado, preservando o `id` original mesmo que
  /// o título mude (ao contrário de `salvarEdital`, que recalcularia o id
  /// a partir do novo título e criaria um registro duplicado).
  Future<Map<String, Object?>?> editarEdital(
    String id,
    Map<String, Object?> edital,
  );
  Future<void> excluirEdital(String id);

  /// Candidatos achados pelo buscador automático, aguardando revisão manual
  /// antes de entrar no catálogo Premium.
  Future<List<Map<String, Object?>>> listarCandidatosEdital();
  Future<void> aprovarCandidatoEdital(
    int id, {
    required String titulo,
    required String orgao,
  });
  Future<void> rejeitarCandidatoEdital(int id);
}

class SessaoInvalida implements Exception {
  const SessaoInvalida();
}

class AcessoNegado implements Exception {
  const AcessoNegado();
}

class FalhaAdministrativa implements Exception {
  const FalhaAdministrativa([this.mensagem]);

  /// Motivo de validação vindo do servidor, quando houver.
  final String? mensagem;
}

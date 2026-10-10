/// Planos que a licenciadora aceita (`planosPermitidos` em
/// `tool/licenciadora/lib/banco_licencas.dart`); `null` é o vitalício.
const planosPermitidos = <int?>[30, 60, 90, 365, null];

class AdminUser {
  const AdminUser({
    required this.id,
    required this.nome,
    required this.email,
    required this.ativo,
    this.papel = '',
    this.planoDias,
    this.liberado = false,
    this.licencaAtiva = false,
    this.validoAte,
  });

  final int id;
  final String nome;
  final String email;
  final bool ativo;

  /// `ADMIN` ou `USUARIO`. No modo `combined` o login da Vercel aceita os
  /// dois, então o app precisa recusar sozinho quem não é administrador.
  final String papel;

  /// Duração do plano em dias; `null` é o plano vitalício.
  final int? planoDias;
  final bool liberado;
  final bool licencaAtiva;
  final DateTime? validoAte;

  bool get isAdmin => papel == 'ADMIN';

  bool get podeReceberEdital =>
      ativo &&
      liberado &&
      licencaAtiva &&
      validoAte != null &&
      validoAte!.isAfter(DateTime.now());

  factory AdminUser.fromJson(Map<String, Object?> json) => AdminUser(
    id: (json['id'] as num?)?.toInt() ?? 0,
    nome: json['nome'] as String? ?? '',
    email: json['email'] as String? ?? '',
    ativo: json['ativo'] as bool? ?? true,
    papel: json['papel'] as String? ?? '',
    // A listagem devolve a coluna crua; o login e `/api/me`, o nome da API.
    planoDias: ((json['plano_dias'] ?? json['planoDias']) as num?)?.toInt(),
    liberado: json['liberado'] as bool? ?? false,
    licencaAtiva: json['ativa'] as bool? ?? false,
    validoAte: DateTime.tryParse(json['valido_ate'] as String? ?? ''),
  );
}

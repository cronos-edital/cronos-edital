class AdminUser {
  const AdminUser({
    required this.id,
    required this.nome,
    required this.email,
    required this.ativo,
    this.liberado = false,
    this.licencaAtiva = false,
    this.validoAte,
  });

  final int id;
  final String nome;
  final String email;
  final bool ativo;
  final bool liberado;
  final bool licencaAtiva;
  final DateTime? validoAte;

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
    liberado: json['liberado'] as bool? ?? false,
    licencaAtiva: json['ativa'] as bool? ?? false,
    validoAte: DateTime.tryParse(json['valido_ate'] as String? ?? ''),
  );
}

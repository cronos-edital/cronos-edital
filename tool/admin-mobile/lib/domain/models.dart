class AdminUser {
  const AdminUser({
    required this.id,
    required this.nome,
    required this.email,
    required this.ativo,
  });

  final int id;
  final String nome;
  final String email;
  final bool ativo;

  factory AdminUser.fromJson(Map<String, Object?> json) => AdminUser(
    id: (json['id'] as num?)?.toInt() ?? 0,
    nome: json['nome'] as String? ?? '',
    email: json['email'] as String? ?? '',
    ativo: json['ativo'] as bool? ?? true,
  );
}

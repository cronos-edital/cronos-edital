enum EstadoSessaoFoco { executando, pausada, encerradaPendente }

class SessaoFoco {
  static const int versaoSchemaAtual = 1;

  final int schemaVersion;
  final String id;
  final String concursoId;
  final String concursoNome;
  final String materiaId;
  final String materiaNome;
  final String? topicoId;
  final EstadoSessaoFoco estado;
  final DateTime iniciadoEm;
  final int duracaoAcumuladaSegundos;
  final DateTime? retomadoEm;
  final DateTime updatedAt;
  final String origemUltimaTransicao;
  final bool modoFocoAtivo;
  final bool historicoRegistrado;

  const SessaoFoco({
    this.schemaVersion = versaoSchemaAtual,
    required this.id,
    required this.concursoId,
    required this.concursoNome,
    required this.materiaId,
    required this.materiaNome,
    this.topicoId,
    required this.estado,
    required this.iniciadoEm,
    required this.duracaoAcumuladaSegundos,
    required this.retomadoEm,
    required this.updatedAt,
    required this.origemUltimaTransicao,
    required this.modoFocoAtivo,
    required this.historicoRegistrado,
  });

  factory SessaoFoco.fromJson(Map<String, dynamic> json) {
    final schemaVersion = _requiredInt(json, 'schemaVersion');
    if (schemaVersion != versaoSchemaAtual) {
      throw FormatException(
        'Versão de SessaoFoco incompatível: $schemaVersion',
      );
    }

    final estadoNome = _requiredString(json, 'estado');
    final estado = EstadoSessaoFoco.values.where((item) {
      return item.name == estadoNome;
    }).firstOrNull;
    if (estado == null) {
      throw FormatException('Estado de SessaoFoco inválido: $estadoNome');
    }

    final retomadoRaw = json['retomadoEm'];
    final retomadoEm = retomadoRaw == null
        ? null
        : _parseDate(retomadoRaw, 'retomadoEm');
    if (estado == EstadoSessaoFoco.executando && retomadoEm == null) {
      throw const FormatException(
        'retomadoEm é obrigatório para sessão em execução',
      );
    }

    final duracao = _requiredInt(json, 'duracaoAcumuladaSegundos');
    if (duracao < 0) {
      throw const FormatException(
        'duracaoAcumuladaSegundos não pode ser negativa',
      );
    }

    return SessaoFoco(
      schemaVersion: schemaVersion,
      id: _requiredString(json, 'id'),
      concursoId: _requiredString(json, 'concursoId'),
      concursoNome: _requiredString(json, 'concursoNome'),
      materiaId: _requiredString(json, 'materiaId'),
      materiaNome: _requiredString(json, 'materiaNome'),
      topicoId: _optionalString(json, 'topicoId'),
      estado: estado,
      iniciadoEm: _parseDate(json['iniciadoEm'], 'iniciadoEm'),
      duracaoAcumuladaSegundos: duracao,
      retomadoEm: retomadoEm,
      updatedAt: _parseDate(json['updatedAt'], 'updatedAt'),
      origemUltimaTransicao: _requiredString(json, 'origemUltimaTransicao'),
      modoFocoAtivo: _requiredBool(json, 'modoFocoAtivo'),
      historicoRegistrado: _requiredBool(json, 'historicoRegistrado'),
    );
  }

  int duracaoEm(DateTime agora) {
    if (estado != EstadoSessaoFoco.executando || retomadoEm == null) {
      return duracaoAcumuladaSegundos;
    }
    final decorridos = agora.difference(retomadoEm!).inSeconds;
    return duracaoAcumuladaSegundos + (decorridos < 0 ? 0 : decorridos);
  }

  SessaoFoco pausar(DateTime agora, String origem) {
    if (estado != EstadoSessaoFoco.executando) return this;
    return _copyWith(
      estado: EstadoSessaoFoco.pausada,
      duracaoAcumuladaSegundos: duracaoEm(agora),
      limparRetomadoEm: true,
      updatedAt: agora,
      origemUltimaTransicao: origem,
    );
  }

  SessaoFoco retomar(DateTime agora, String origem) {
    if (estado != EstadoSessaoFoco.pausada) return this;
    return _copyWith(
      estado: EstadoSessaoFoco.executando,
      retomadoEm: agora,
      updatedAt: agora,
      origemUltimaTransicao: origem,
    );
  }

  SessaoFoco encerrar(DateTime agora, String origem) {
    if (estado == EstadoSessaoFoco.encerradaPendente) return this;
    return _copyWith(
      estado: EstadoSessaoFoco.encerradaPendente,
      duracaoAcumuladaSegundos: duracaoEm(agora),
      limparRetomadoEm: true,
      updatedAt: agora,
      origemUltimaTransicao: origem,
    );
  }

  SessaoFoco marcarHistoricoRegistrado(DateTime agora) {
    if (historicoRegistrado) return this;
    return _copyWith(historicoRegistrado: true, updatedAt: agora);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'schemaVersion': schemaVersion,
    'id': id,
    'concursoId': concursoId,
    'concursoNome': concursoNome,
    'materiaId': materiaId,
    'materiaNome': materiaNome,
    if (topicoId != null) 'topicoId': topicoId,
    'estado': estado.name,
    'iniciadoEm': iniciadoEm.toUtc().toIso8601String(),
    'duracaoAcumuladaSegundos': duracaoAcumuladaSegundos,
    if (retomadoEm != null) 'retomadoEm': retomadoEm!.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'origemUltimaTransicao': origemUltimaTransicao,
    'modoFocoAtivo': modoFocoAtivo,
    'historicoRegistrado': historicoRegistrado,
  };

  SessaoFoco _copyWith({
    EstadoSessaoFoco? estado,
    int? duracaoAcumuladaSegundos,
    DateTime? retomadoEm,
    bool limparRetomadoEm = false,
    DateTime? updatedAt,
    String? origemUltimaTransicao,
    bool? historicoRegistrado,
  }) {
    return SessaoFoco(
      schemaVersion: schemaVersion,
      id: id,
      concursoId: concursoId,
      concursoNome: concursoNome,
      materiaId: materiaId,
      materiaNome: materiaNome,
      topicoId: topicoId,
      estado: estado ?? this.estado,
      iniciadoEm: iniciadoEm,
      duracaoAcumuladaSegundos:
          duracaoAcumuladaSegundos ?? this.duracaoAcumuladaSegundos,
      retomadoEm: limparRetomadoEm ? null : (retomadoEm ?? this.retomadoEm),
      updatedAt: updatedAt ?? this.updatedAt,
      origemUltimaTransicao:
          origemUltimaTransicao ?? this.origemUltimaTransicao,
      modoFocoAtivo: modoFocoAtivo,
      historicoRegistrado: historicoRegistrado ?? this.historicoRegistrado,
    );
  }

  static String _requiredString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('$key deve ser texto não vazio');
    }
    return value;
  }

  static String? _optionalString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value == null) return null;
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('$key deve ser texto não vazio ou null');
    }
    return value;
  }

  static int _requiredInt(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! int) throw FormatException('$key deve ser inteiro');
    return value;
  }

  static bool _requiredBool(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! bool) throw FormatException('$key deve ser booleano');
    return value;
  }

  static DateTime _parseDate(Object? value, String key) {
    if (value is! String) throw FormatException('$key deve ser data ISO 8601');
    final parsed = DateTime.tryParse(value);
    if (parsed == null) throw FormatException('$key deve ser data ISO 8601');
    return parsed;
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    for (final value in this) {
      return value;
    }
    return null;
  }
}

import 'dart:convert';

import '../../db/app_storage.dart';

/// Tipos de lembrete — cada um pode ser ligado/desligado (#66).
enum TipoLembrete {
  resumoDiario(
    'resumo',
    'Resumo diário',
    'Revisões, flashcards e prazos do dia',
  ),
  revisoesAtrasadas(
    'atrasadas',
    'Revisões atrasadas',
    'Aviso quando há revisões vencidas',
  ),
  prazos('prazos', 'Prazos do concurso', 'Inscrição, isenção, pagamento etc.'),
  prova('prova', 'Contagem da prova', 'D-30, D-7 e D-1'),
  streak('streak', 'Sequência em risco', 'Fim do dia sem estudo registrado'),
  metas('metas', 'Metas', 'Lembrete de metas diárias/semanais');

  const TipoLembrete(this.id, this.rotulo, this.descricao);
  final String id;
  final String rotulo;
  final String descricao;
}

/// Um lembrete concreto, pronto para ser agendado.
class Lembrete {
  const Lembrete({
    required this.id,
    required this.tipo,
    required this.quando,
    required this.titulo,
    required this.corpo,
  });

  /// Id estável (mesmo conteúdo => mesmo id) para evitar duplicatas.
  final int id;
  final TipoLembrete tipo;
  final DateTime quando;
  final String titulo;
  final String corpo;

  Map<String, dynamic> toNativeJson() => {
    'id': id,
    'at': quando.millisecondsSinceEpoch,
    'title': titulo,
    'body': corpo,
    'kind': tipo.id,
  };

  @override
  String toString() => 'Lembrete(${tipo.id}, $quando, $titulo)';
}

/// Horário `HH:mm` em minutos desde meia-noite.
class HoraDoDia {
  const HoraDoDia(this.hora, this.minuto);
  final int hora;
  final int minuto;

  int get minutos => hora * 60 + minuto;

  static HoraDoDia? parse(Object? raw) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch('${raw ?? ''}');
    if (m == null) return null;
    final h = int.parse(m.group(1)!);
    final mi = int.parse(m.group(2)!);
    if (h > 23 || mi > 59) return null;
    return HoraDoDia(h, mi);
  }

  @override
  String toString() =>
      '${hora.toString().padLeft(2, '0')}:${minuto.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) =>
      other is HoraDoDia && other.hora == hora && other.minuto == minuto;

  @override
  int get hashCode => Object.hash(hora, minuto);
}

/// Preferências de notificação (issue #66), salvas localmente.
class PreferenciasLembretes {
  const PreferenciasLembretes({
    this.ativo = false,
    this.tiposAtivos = const {
      TipoLembrete.resumoDiario,
      TipoLembrete.revisoesAtrasadas,
      TipoLembrete.prazos,
      TipoLembrete.prova,
      TipoLembrete.streak,
      TipoLembrete.metas,
    },
    this.horaResumo = const HoraDoDia(8, 0),
    this.horaStreak = const HoraDoDia(20, 0),
    this.silencioInicio = const HoraDoDia(22, 0),
    this.silencioFim = const HoraDoDia(7, 0),
    this.silencioAtivo = true,
    this.antecedenciaPrazosDias = const [3, 1, 0],
    this.antecedenciaProvaDias = const [30, 7, 1],
  });

  static const chave = 'lembretes_prefs_v1';

  /// Interruptor geral (desligado até o usuário ativar — é quando a
  /// permissão é pedida).
  final bool ativo;
  final Set<TipoLembrete> tiposAtivos;
  final HoraDoDia horaResumo;
  final HoraDoDia horaStreak;
  final HoraDoDia silencioInicio;
  final HoraDoDia silencioFim;
  final bool silencioAtivo;
  final List<int> antecedenciaPrazosDias;
  final List<int> antecedenciaProvaDias;

  bool tipoAtivo(TipoLembrete t) => ativo && tiposAtivos.contains(t);

  /// Está dentro da janela de silêncio (que pode cruzar a meia-noite)?
  bool emSilencio(DateTime t) {
    if (!silencioAtivo) return false;
    final m = t.hour * 60 + t.minute;
    final ini = silencioInicio.minutos;
    final fim = silencioFim.minutos;
    if (ini == fim) return false;
    return ini < fim ? (m >= ini && m < fim) : (m >= ini || m < fim);
  }

  /// Adia [t] para o fim da janela de silêncio, se necessário.
  DateTime respeitarSilencio(DateTime t) {
    if (!emSilencio(t)) return t;
    var fim = DateTime(
      t.year,
      t.month,
      t.day,
      silencioFim.hora,
      silencioFim.minuto,
    );
    if (!fim.isAfter(t)) {
      fim = DateTime(fim.year, fim.month, fim.day + 1, fim.hour, fim.minute);
    }
    return fim;
  }

  PreferenciasLembretes copyWith({
    bool? ativo,
    Set<TipoLembrete>? tiposAtivos,
    HoraDoDia? horaResumo,
    HoraDoDia? horaStreak,
    HoraDoDia? silencioInicio,
    HoraDoDia? silencioFim,
    bool? silencioAtivo,
    List<int>? antecedenciaPrazosDias,
    List<int>? antecedenciaProvaDias,
  }) => PreferenciasLembretes(
    ativo: ativo ?? this.ativo,
    tiposAtivos: tiposAtivos ?? this.tiposAtivos,
    horaResumo: horaResumo ?? this.horaResumo,
    horaStreak: horaStreak ?? this.horaStreak,
    silencioInicio: silencioInicio ?? this.silencioInicio,
    silencioFim: silencioFim ?? this.silencioFim,
    silencioAtivo: silencioAtivo ?? this.silencioAtivo,
    antecedenciaPrazosDias:
        antecedenciaPrazosDias ?? this.antecedenciaPrazosDias,
    antecedenciaProvaDias: antecedenciaProvaDias ?? this.antecedenciaProvaDias,
  );

  Map<String, dynamic> toJson() => {
    'ativo': ativo,
    'tipos': [for (final t in tiposAtivos) t.id],
    'horaResumo': '$horaResumo',
    'horaStreak': '$horaStreak',
    'silencioInicio': '$silencioInicio',
    'silencioFim': '$silencioFim',
    'silencioAtivo': silencioAtivo,
    'prazos': antecedenciaPrazosDias,
    'prova': antecedenciaProvaDias,
  };

  factory PreferenciasLembretes.fromJson(Object? raw) {
    const p = PreferenciasLembretes();
    if (raw is! Map) return p;
    List<int> dias(Object? v, List<int> padrao) {
      if (v is! List) return padrao;
      final l =
          v
              .whereType<num>()
              .map((n) => n.toInt())
              .where((n) => n >= 0 && n <= 365)
              .toSet()
              .toList()
            ..sort((a, b) => b.compareTo(a));
      return l;
    }

    final tipos = raw['tipos'];
    return PreferenciasLembretes(
      ativo: raw['ativo'] == true,
      tiposAtivos: tipos is List
          ? {
              for (final t in TipoLembrete.values)
                if (tipos.contains(t.id)) t,
            }
          : p.tiposAtivos,
      horaResumo: HoraDoDia.parse(raw['horaResumo']) ?? p.horaResumo,
      horaStreak: HoraDoDia.parse(raw['horaStreak']) ?? p.horaStreak,
      silencioInicio:
          HoraDoDia.parse(raw['silencioInicio']) ?? p.silencioInicio,
      silencioFim: HoraDoDia.parse(raw['silencioFim']) ?? p.silencioFim,
      silencioAtivo: raw['silencioAtivo'] != false,
      antecedenciaPrazosDias: dias(raw['prazos'], p.antecedenciaPrazosDias),
      antecedenciaProvaDias: dias(raw['prova'], p.antecedenciaProvaDias),
    );
  }

  static Future<PreferenciasLembretes> carregar([AppStorage? storage]) async {
    final s = storage ?? await AppStorage.getInstance();
    final raw = s.getString(chave);
    if (raw == null || raw.isEmpty) return const PreferenciasLembretes();
    try {
      return PreferenciasLembretes.fromJson(jsonDecode(raw));
    } on FormatException {
      return const PreferenciasLembretes();
    }
  }

  Future<void> salvar([AppStorage? storage]) async {
    final s = storage ?? await AppStorage.getInstance();
    await s.setString(chave, jsonEncode(toJson()));
  }
}

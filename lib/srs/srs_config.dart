import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../db/app_storage.dart';
import 'fsrs.dart';

/// Algoritmos de repetição espaçada suportados.
enum AlgoritmoSrs {
  sm2('sm2', 'SM-2 (clássico)'),
  fsrs('fsrs', 'FSRS-6 (recomendado)');

  const AlgoritmoSrs(this.id, this.rotulo);
  final String id;
  final String rotulo;

  static AlgoritmoSrs fromId(Object? id) => AlgoritmoSrs.values.firstWhere(
    (a) => a.id == id,
    orElse: () => AlgoritmoSrs.sm2,
  );
}

/// Configuração global de repetição espaçada, persistida localmente.
///
/// O baralho pode sobrescrever o algoritmo com o campo `srsAlgoritmo`
/// (`'sm2'` | `'fsrs'`); o resto da configuração é global.
@immutable
class SrsConfig {
  const SrsConfig({
    this.algoritmo = AlgoritmoSrs.fsrs,
    this.retencaoDesejada = 0.9,
    this.intervaloMaximo = 36500,
    this.parametros,
    this.parametrosOtimizadosEm,
  });

  static const chave = 'srs_config_v1';
  static const retencaoMinima = 0.70;
  static const retencaoMaxima = 0.97;

  final AlgoritmoSrs algoritmo;
  final double retencaoDesejada;
  final int intervaloMaximo;

  /// Pesos do FSRS ajustados pelo otimizador; `null` = padrão.
  final List<double>? parametros;
  final DateTime? parametrosOtimizadosEm;

  /// Configuração em uso no app (carregada no início).
  static final ValueNotifier<SrsConfig> atual = ValueNotifier(
    const SrsConfig(),
  );

  List<double> get parametrosEfetivos => parametros ?? fsrsDefaultParameters;

  SrsConfig copyWith({
    AlgoritmoSrs? algoritmo,
    double? retencaoDesejada,
    int? intervaloMaximo,
    List<double>? parametros,
    bool limparParametros = false,
    DateTime? parametrosOtimizadosEm,
  }) {
    return SrsConfig(
      algoritmo: algoritmo ?? this.algoritmo,
      retencaoDesejada: retencaoDesejada ?? this.retencaoDesejada,
      intervaloMaximo: intervaloMaximo ?? this.intervaloMaximo,
      parametros: limparParametros ? null : (parametros ?? this.parametros),
      parametrosOtimizadosEm: limparParametros
          ? null
          : (parametrosOtimizadosEm ?? this.parametrosOtimizadosEm),
    );
  }

  /// Algoritmo efetivo para um baralho (override opcional por baralho).
  AlgoritmoSrs algoritmoParaDeck(Map? deck) {
    final override = deck?['srsAlgoritmo'];
    if (override == 'sm2' || override == 'fsrs') {
      return AlgoritmoSrs.fromId(override);
    }
    return algoritmo;
  }

  FsrsScheduler scheduler({bool fuzz = true}) => FsrsScheduler(
    parameters: parametrosEfetivos,
    desiredRetention: retencaoDesejada,
    maximumInterval: intervaloMaximo,
    enableFuzzing: fuzz,
  );

  Map<String, dynamic> toJson() => {
    'algoritmo': algoritmo.id,
    'retencaoDesejada': retencaoDesejada,
    'intervaloMaximo': intervaloMaximo,
    'parametros': parametros,
    'parametrosOtimizadosEm': parametrosOtimizadosEm?.toIso8601String(),
  };

  /// Lê a configuração tolerando valores inválidos (cai no padrão campo a
  /// campo, nunca lança).
  factory SrsConfig.fromJson(Object? raw) {
    if (raw is! Map) return const SrsConfig();
    final ret = raw['retencaoDesejada'];
    final max = raw['intervaloMaximo'];
    List<double>? params;
    final rawParams = raw['parametros'];
    if (rawParams is List && rawParams.every((p) => p is num)) {
      final lista = rawParams.cast<num>().map((p) => p.toDouble()).toList();
      try {
        FsrsScheduler.validarParametros(lista);
        params = lista;
      } on ArgumentError {
        params = null;
      }
    }
    return SrsConfig(
      algoritmo: AlgoritmoSrs.fromId(raw['algoritmo']),
      retencaoDesejada: ret is num
          ? ret.toDouble().clamp(retencaoMinima, retencaoMaxima).toDouble()
          : 0.9,
      intervaloMaximo: max is num ? max.toInt().clamp(1, 36500).toInt() : 36500,
      parametros: params,
      parametrosOtimizadosEm: params == null
          ? null
          : DateTime.tryParse(raw['parametrosOtimizadosEm']?.toString() ?? ''),
    );
  }

  static Future<SrsConfig> carregar([AppStorage? storage]) async {
    final s = storage ?? await AppStorage.getInstance();
    final raw = s.getString(chave);
    SrsConfig config;
    if (raw == null || raw.isEmpty) {
      // Instalações antigas continuam no SM-2 até o usuário escolher; quem
      // nunca usou flashcards começa direto no FSRS.
      final temCards = (s.getString('ct_flashcards') ?? '[]').length > 2;
      config = SrsConfig(
        algoritmo: temCards ? AlgoritmoSrs.sm2 : AlgoritmoSrs.fsrs,
      );
    } else {
      try {
        config = SrsConfig.fromJson(jsonDecode(raw));
      } on FormatException {
        config = const SrsConfig();
      }
    }
    atual.value = config;
    return config;
  }

  Future<void> salvar([AppStorage? storage]) async {
    final s = storage ?? await AppStorage.getInstance();
    await s.setString(chave, jsonEncode(toJson()));
    atual.value = this;
  }

  @override
  bool operator ==(Object other) =>
      other is SrsConfig &&
      other.algoritmo == algoritmo &&
      other.retencaoDesejada == retencaoDesejada &&
      other.intervaloMaximo == intervaloMaximo &&
      listEquals(other.parametros, parametros);

  @override
  int get hashCode => Object.hash(
    algoritmo,
    retencaoDesejada,
    intervaloMaximo,
    parametros == null ? null : Object.hashAll(parametros!),
  );
}

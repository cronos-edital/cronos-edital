import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'assinante_service.dart';
import 'offline_license.dart';

/// Uma entrega de edital premium vinculada a este dispositivo.
class NotificacaoEdital {
  const NotificacaoEdital({
    required this.id,
    required this.editalId,
    required this.titulo,
    required this.orgao,
    required this.criadoEm,
    this.lidoEm,
  });

  final int id;
  final String editalId;
  final String titulo;
  final String orgao;
  final DateTime criadoEm;
  final DateTime? lidoEm;

  bool get lida => lidoEm != null;

  factory NotificacaoEdital.fromJson(Map<String, dynamic> json) =>
      NotificacaoEdital(
        id: json['id'] as int,
        editalId: json['edital_id'] as String,
        titulo: json['titulo'] as String? ?? '',
        orgao: json['orgao'] as String? ?? '',
        criadoEm: DateTime.parse(json['criado_em'] as String).toUtc(),
        lidoEm: json['lido_em'] == null
            ? null
            : DateTime.parse(json['lido_em'] as String).toUtc(),
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'edital_id': editalId,
    'titulo': titulo,
    'orgao': orgao,
    'criado_em': criadoEm.toIso8601String(),
    'lido_em': lidoEm?.toIso8601String(),
  };
}

/// Caixa exibida na tela. [erroDeSincronizacao] separa "não há entregas" de
/// "mostrando histórico salvo porque o servidor não respondeu": um 401/403 ou
/// uma queda de rede nunca viram caixa vazia.
class CaixaNotificacoes {
  const CaixaNotificacoes({
    required this.items,
    required this.unreadCount,
    this.erroDeSincronizacao = false,
  });

  final List<NotificacaoEdital> items;
  final int unreadCount;
  final bool erroDeSincronizacao;

  CaixaNotificacoes copyWith({
    List<NotificacaoEdital>? items,
    int? unreadCount,
    bool? erroDeSincronizacao,
  }) => CaixaNotificacoes(
    items: items ?? this.items,
    unreadCount: unreadCount ?? this.unreadCount,
    erroDeSincronizacao: erroDeSincronizacao ?? this.erroDeSincronizacao,
  );
}

class NotificacoesEditaisService {
  NotificacoesEditaisService({
    http.Client? client,
    OfflineLicenseService? licenseService,
  }) : _client = client ?? http.Client(),
       _licenseService = licenseService ?? OfflineLicenseService.instance;

  /// Instância única usada pela interface. O ciclo de vida do app sincroniza
  /// por ela; telas recebem o mesmo estado e o mesmo contador.
  static final NotificacoesEditaisService instance =
      NotificacoesEditaisService();

  static const String cacheKey = 'notificacoes_editais_cache_v1';
  final http.Client _client;
  final OfflineLicenseService _licenseService;

  /// Última caixa conhecida em memória; fonte da verdade para o contador do
  /// badge e para o espelho das entregas já lidas.
  CaixaNotificacoes? _cache;

  /// Contador de não lidas observável pela interface. O badge da tela inicial
  /// escuta este notifier, então nenhuma tela precisa fazer polling.
  final ValueNotifier<int> naoLidas = ValueNotifier<int>(0);

  /// Carrega a caixa do servidor. Sem licença ativa não há chamada alguma: o
  /// app devolve o que já tem em cache. Com licença, uma falha preserva o
  /// histórico e apenas marca [CaixaNotificacoes.erroDeSincronizacao].
  Future<CaixaNotificacoes?> carregar() async {
    final token = await _licenseService.activeToken();
    if (token == null) {
      final local = _cache ?? await _lerCache();
      _publicarContador(local);
      return local;
    }

    final http.Response response;
    try {
      response = await _client.get(
        Uri.parse('$kPainelAssinanteUrl/api/dispositivo/notificacoes-editais'),
        headers: await _headers(token),
      );
    } on Object {
      final preservada = await _preservandoCache();
      _publicarContador(preservada);
      return preservada;
    }

    if (response.statusCode != 200) {
      final preservada = await _preservandoCache();
      _publicarContador(preservada);
      return preservada;
    }

    try {
      final caixa = _caixaDoCorpo(response.body);
      _cache = caixa;
      await _gravarCache(caixa);
      _publicarContador(caixa);
      return caixa;
    } on FormatException {
      final preservada = await _preservandoCache();
      _publicarContador(preservada);
      return preservada;
    } on TypeError {
      final preservada = await _preservandoCache();
      _publicarContador(preservada);
      return preservada;
    }
  }

  /// Marca a entrega como lida no servidor. Idempotente: repetir o toque em uma
  /// entrega já lida não gera erro nem altera o contador. Sem licença ativa ou
  /// com o servidor recusando, lança — a tela mantém a entrega como não lida.
  Future<NotificacaoEdital> marcarComoLida(NotificacaoEdital item) async {
    final token = await _licenseService.activeToken();
    if (token == null) throw StateError('Licença Premium não está ativa.');

    final http.Response response;
    try {
      response = await _client.patch(
        Uri.parse(
          '$kPainelAssinanteUrl/api/dispositivo/notificacoes-editais'
          '/${item.id}/lida',
        ),
        headers: await _headers(token),
      );
    } on Object {
      throw StateError('Não foi possível marcar a notificação como lida.');
    }
    if (response.statusCode != 200) {
      throw StateError('Não foi possível marcar a notificação como lida.');
    }

    final atualizada = NotificacaoEdital.fromJson(
      Map<String, dynamic>.from(jsonDecode(response.body) as Map),
    );
    final atual = _cache;
    if (atual != null) {
      final jaLida = atual.items.any(
        (entrega) => entrega.id == atualizada.id && entrega.lida,
      );
      final caixa = atual.copyWith(
        items: atual.items
            .map(
              (entrega) => entrega.id == atualizada.id ? atualizada : entrega,
            )
            .toList(),
        unreadCount: atual.unreadCount - ((jaLida || item.lida) ? 0 : 1),
      );
      _cache = caixa;
      await _gravarCache(caixa);
      _publicarContador(caixa);
    }
    return atualizada;
  }

  CaixaNotificacoes? get cache => _cache;

  void _publicarContador(CaixaNotificacoes? caixa) {
    naoLidas.value = caixa?.unreadCount ?? 0;
  }

  Future<Map<String, String>> _headers(String token) async => {
    'Authorization': 'Bearer $token',
    'X-Device-Code': await _licenseService.deviceCode(),
  };

  Future<CaixaNotificacoes?> _preservandoCache() async {
    final atual = _cache ?? await _lerCache();
    if (atual == null) return null;
    final marcado = atual.copyWith(erroDeSincronizacao: true);
    _cache = marcado;
    return marcado;
  }

  CaixaNotificacoes _caixaDoCorpo(String corpo) {
    final data = jsonDecode(corpo) as Map<String, dynamic>;
    final items = (data['items'] as List? ?? const <Object?>[])
        .map(
          (item) => NotificacaoEdital.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList();
    return CaixaNotificacoes(
      items: items,
      unreadCount: data['unreadCount'] as int? ?? 0,
    );
  }

  Future<void> _gravarCache(CaixaNotificacoes caixa) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      cacheKey,
      jsonEncode(<String, Object>{
        'items': caixa.items.map((item) => item.toJson()).toList(),
        'unreadCount': caixa.unreadCount,
      }),
    );
  }

  Future<CaixaNotificacoes?> _lerCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(cacheKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return _caixaDoCorpo(raw);
    } on FormatException {
      // Cache gravado por uma versão anterior do app: descarta em vez de
      // derrubar a tela de notificações.
      await prefs.remove(cacheKey);
      return null;
    } on TypeError {
      await prefs.remove(cacheKey);
      return null;
    }
  }
}

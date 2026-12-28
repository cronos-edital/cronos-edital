import 'dart:convert';

import '../protocol/sync_protocol.dart';
import 'hlc.dart';
import 'sync_schema.dart';

class SyncOp {
  const SyncOp({
    required this.colecao,
    required this.id,
    required this.hlc,
    this.apagado = false,
    this.payload,
  });

  final String colecao;
  final String id;
  final String hlc;
  final bool apagado;
  final Map<String, dynamic>? payload;

  Map<String, dynamic> toJson() => {
    'c': colecao,
    'id': id,
    'hlc': hlc,
    if (apagado) 'del': true,
    if (!apagado) 'payload': payload,
  };

  /// Valida estrutura e limites de um op vindo de fora (Drive/arquivo).
  /// Lança [SyncOpInvalido] em qualquer desvio.
  factory SyncOp.deJson(Object? bruto) {
    if (bruto is! Map) throw const SyncOpInvalido('op não é objeto');
    final c = bruto['c'];
    final id = bruto['id'];
    final hlc = bruto['hlc'];
    if (c is! String || !colecoesAceitas.contains(c)) {
      throw SyncOpInvalido('coleção desconhecida: $c');
    }
    if (id is! String || id.isEmpty || id.length > SyncProtocol.maxIdLength) {
      throw const SyncOpInvalido('id inválido');
    }
    if (hlc is! String || Hlc.tentarLer(hlc) == null) {
      throw const SyncOpInvalido('hlc inválido');
    }
    final apagado = bruto['del'] == true;
    Map<String, dynamic>? payload;
    if (!apagado) {
      final p = bruto['payload'];
      if (p is! Map) throw const SyncOpInvalido('payload ausente');
      payload = Map<String, dynamic>.from(p);
      if (payload['id']?.toString() != id) {
        throw const SyncOpInvalido('payload.id difere do id do op');
      }
      if (jsonEncode(payload).length > SyncProtocol.maxPayloadBytes) {
        throw const SyncOpInvalido('payload grande demais');
      }
    }
    return SyncOp(
      colecao: c,
      id: id,
      hlc: hlc,
      apagado: apagado,
      payload: payload,
    );
  }
}

class SyncOpInvalido implements Exception {
  const SyncOpInvalido(this.motivo);
  final String motivo;
  @override
  String toString() => 'SyncOpInvalido: $motivo';
}

import 'dart:convert';

import '../db/app_storage.dart';
import '../domain/models/sessao_foco.dart';
import '../log_utils.dart';

abstract interface class SessaoFocoRepository {
  Future<SessaoFoco?> ler();

  Future<void> salvar(SessaoFoco sessao);

  Future<void> remover();
}

class AppStorageSessaoFocoRepository implements SessaoFocoRepository {
  static const storageKey = 'ct_sessao_foco_ativa';

  final AppStorage _storage;

  const AppStorageSessaoFocoRepository(this._storage);

  @override
  Future<SessaoFoco?> ler() async {
    final raw = _storage.getString(storageKey);
    if (raw == null || raw.isEmpty) return null;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        throw const FormatException('Snapshot de sessão foco deve ser objeto');
      }
      return SessaoFoco.fromJson(Map<String, dynamic>.from(decoded));
    } catch (error, stackTrace) {
      logErroTratado('AppStorageSessaoFocoRepository.ler', error, stackTrace);
      await remover();
      return null;
    }
  }

  @override
  Future<void> salvar(SessaoFoco sessao) async {
    await _storage.setString(storageKey, jsonEncode(sessao.toJson()));
  }

  @override
  Future<void> remover() async {
    await _storage.remove(storageKey);
  }
}

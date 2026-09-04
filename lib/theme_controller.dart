import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Controla o ThemeMode do app (claro / escuro / automático) e persiste a
/// escolha em SharedPreferences, para o app abrir sempre no tema que o
/// usuário escolheu da última vez.
class ThemeController {
  ThemeController._();
  static final ThemeController instance = ThemeController._();

  static const _chave = 'ct_theme_mode';

  final ValueNotifier<ThemeMode> modeNotifier = ValueNotifier(ThemeMode.system);

  Future<void> carregar() async {
    final prefs = await SharedPreferences.getInstance();
    modeNotifier.value = _fromString(prefs.getString(_chave));
  }

  Future<void> definir(ThemeMode modo) async {
    modeNotifier.value = modo;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_chave, _toString(modo));
  }

  ThemeMode _fromString(String? valor) {
    switch (valor) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  String _toString(ThemeMode modo) {
    switch (modo) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.system:
        return 'system';
    }
  }
}
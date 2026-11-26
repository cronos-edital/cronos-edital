import 'package:flutter/material.dart';

import 'ui/transicao_profundidade.dart';

class AppBrand {
  AppBrand._();

  static const name = 'Cronos Edital';
  static const tagline = 'Organize seu edital. Evolua seus estudos.';
  static const navy = Color(0xFF0B1533);
  static const deep = Color(0xFF0B1F5C);
  static const blue = Color(0xFF1D4ED8);
  static const sky = Color(0xFF5B8CFF);
  static const gold = Color(0xFFF5B301);
  static const emerald = Color(0xFF059669);
  static const slate = Color(0xFFE4EAF6);
  static const mist = Color(0xFFF3F6FC);
  static const muted = Color(0xFF5B6B8C);
}

/// Tema "Realeza": azul profundo com destaques em dourado.
class AppTheme {
  AppTheme._();

  static ThemeData get light => _tema(Brightness.light);

  static ThemeData get dark => _tema(Brightness.dark);

  static ThemeData _tema(Brightness brilho) {
    final claro = brilho == Brightness.light;
    final cartao = claro ? Colors.white : const Color(0xFF101B45);
    final texto = claro ? AppBrand.navy : AppBrand.mist;
    final borda = claro ? AppBrand.slate : const Color(0xFF1E2C66);
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: AppBrand.blue,
          brightness: brilho,
        ).copyWith(
          primary: claro ? AppBrand.blue : AppBrand.sky,
          onPrimary: claro ? Colors.white : const Color(0xFF071030),
          secondary: AppBrand.gold,
          onSecondary: AppBrand.deep,
          surface: cartao,
          onSurface: texto,
          onSurfaceVariant: claro ? AppBrand.muted : const Color(0xFFA9B7DD),
          outlineVariant: borda,
        );
    final botao = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
    );
    const espacoBotao = EdgeInsets.symmetric(horizontal: 20, vertical: 16);
    final base = claro ? ThemeData.light() : ThemeData.dark();

    return ThemeData(
      useMaterial3: true,
      brightness: brilho,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: claro ? AppBrand.mist : const Color(0xFF071030),
      primaryColor: colorScheme.primary,
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final plataforma in TargetPlatform.values)
            plataforma: const TransicaoProfundidade(),
        },
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppBrand.deep,
        foregroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      // As abas do app ficam sobre a barra azul.
      tabBarTheme: const TabBarThemeData(
        labelColor: Colors.white,
        unselectedLabelColor: Color(0xCCFFFFFF),
        indicatorColor: AppBrand.gold,
      ),
      cardTheme: CardThemeData(
        color: cartao,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: borda),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: colorScheme.primary,
          foregroundColor: colorScheme.onPrimary,
          padding: espacoBotao,
          shape: botao,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(padding: espacoBotao, shape: botao),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppBrand.gold,
        foregroundColor: AppBrand.deep,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppBrand.deep,
        contentTextStyle: const TextStyle(color: Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      textTheme: base.textTheme.apply(bodyColor: texto, displayColor: texto),
    );
  }
}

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

/// Papeis de cor do app (regra 60/30/10).
///
/// - 60% neutro: [superficie] (fundo, cartoes, listas, texto).
/// - 30% marca: [marca] (AppBar, navegacao, botoes primarios, progresso).
/// - 10% destaque: [destaque] (acao principal, aba ativa, streak).
/// Fora da regra ficam as cores de estado: [sucesso], [alerta], [erro].
@immutable
class CronosCores extends ThemeExtension<CronosCores> {
  const CronosCores({
    required this.superficie,
    required this.marca,
    required this.onMarca,
    required this.destaque,
    required this.onDestaque,
    required this.sucesso,
    required this.alerta,
    required this.erro,
    required this.flashcard,
    required this.caderno,
  });

  final Color superficie;
  final Color marca;
  final Color onMarca;
  final Color destaque;
  final Color onDestaque;
  final Color sucesso;
  final Color alerta;
  final Color erro;

  /// Categorias de conteudo na agenda (nao entram na regra 60/30/10).
  final Color flashcard;
  final Color caderno;

  static const claro = CronosCores(
    superficie: AppBrand.mist,
    marca: AppBrand.deep,
    onMarca: Colors.white,
    destaque: AppBrand.gold,
    onDestaque: AppBrand.deep,
    sucesso: AppBrand.emerald,
    alerta: Color(0xFFB45309),
    erro: Color(0xFFB91C1C),
    flashcard: Color(0xFF0F766E),
    caderno: Color(0xFF7E22CE),
  );

  static const escuro = CronosCores(
    superficie: Color(0xFF071030),
    marca: AppBrand.sky,
    onMarca: Color(0xFF071030),
    destaque: AppBrand.gold,
    onDestaque: AppBrand.deep,
    sucesso: Color(0xFF34D399),
    alerta: Color(0xFFFBBF24),
    erro: Color(0xFFF87171),
    flashcard: Color(0xFF2DD4BF),
    caderno: Color(0xFFC084FC),
  );

  @override
  CronosCores copyWith({
    Color? superficie,
    Color? marca,
    Color? onMarca,
    Color? destaque,
    Color? onDestaque,
    Color? sucesso,
    Color? alerta,
    Color? erro,
    Color? flashcard,
    Color? caderno,
  }) => CronosCores(
    superficie: superficie ?? this.superficie,
    marca: marca ?? this.marca,
    onMarca: onMarca ?? this.onMarca,
    destaque: destaque ?? this.destaque,
    onDestaque: onDestaque ?? this.onDestaque,
    sucesso: sucesso ?? this.sucesso,
    alerta: alerta ?? this.alerta,
    erro: erro ?? this.erro,
    flashcard: flashcard ?? this.flashcard,
    caderno: caderno ?? this.caderno,
  );

  @override
  CronosCores lerp(ThemeExtension<CronosCores>? other, double t) {
    if (other is! CronosCores) return this;
    return CronosCores(
      superficie: Color.lerp(superficie, other.superficie, t)!,
      marca: Color.lerp(marca, other.marca, t)!,
      onMarca: Color.lerp(onMarca, other.onMarca, t)!,
      destaque: Color.lerp(destaque, other.destaque, t)!,
      onDestaque: Color.lerp(onDestaque, other.onDestaque, t)!,
      sucesso: Color.lerp(sucesso, other.sucesso, t)!,
      alerta: Color.lerp(alerta, other.alerta, t)!,
      erro: Color.lerp(erro, other.erro, t)!,
      flashcard: Color.lerp(flashcard, other.flashcard, t)!,
      caderno: Color.lerp(caderno, other.caderno, t)!,
    );
  }
}

extension CronosCoresContexto on BuildContext {
  /// Papeis de cor do tema atual (cai no tema claro se nao houver extensao).
  CronosCores get cores =>
      Theme.of(this).extension<CronosCores>() ?? CronosCores.claro;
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
      extensions: [claro ? CronosCores.claro : CronosCores.escuro],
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

import 'package:flutter/material.dart';

import 'ui/transicao_profundidade.dart';

class AppBrand {
  AppBrand._();

  static const name = 'Cronos Edital';
  static const tagline = 'Organize seu edital. Evolua seus estudos.';

  /// Grafite (cabecalho, menu lateral, cartao "Hoje").
  static const graphite = Color(0xFF18181B);
  static const graphiteDark = Color(0xFF17171A);

  /// Azul de marca (progresso, links, selecao).
  static const blue = Color(0xFF2563EB);
  static const blueSoft = Color(0xFF60A5FA);

  /// Lima de destaque (acao principal, aba ativa). Nunca como texto no claro.
  static const lime = Color(0xFFA3E635);
  static const limeSoft = Color(0xFFBEF264);
  static const onLime = Color(0xFF1A2E05);

  static const emerald = Color(0xFF059669);
  static const mist = Color(0xFFF5F5F7);
  static const border = Color(0xFFE4E4E7);
  static const muted = Color(0xFF6B6B76);
}

/// Papeis de cor do app (regra 60/30/10).
///
/// - 60% neutro: [superficie] (fundo, cartoes, listas, texto).
/// - 30% marca: [cabecalho] (grafite: AppBar, cartao Hoje) e [marca]
///   (azul: progresso, aneis, links).
/// - 10% destaque: [destaque] (lima: acao principal, aba ativa). Para icone ou
///   texto sobre fundo claro use [realce], que tem contraste.
/// Fora da regra ficam as cores de estado: [sucesso], [alerta], [erro].
@immutable
class CronosCores extends ThemeExtension<CronosCores> {
  const CronosCores({
    required this.superficie,
    required this.cabecalho,
    required this.onCabecalho,
    required this.marca,
    required this.onMarca,
    required this.realce,
    required this.destaque,
    required this.onDestaque,
    required this.sucesso,
    required this.alerta,
    required this.erro,
    required this.flashcard,
    required this.caderno,
    required this.simulado,
    required this.revisao,
  });

  final Color superficie;
  final Color cabecalho;
  final Color onCabecalho;
  final Color marca;
  final Color onMarca;
  final Color realce;
  final Color destaque;
  final Color onDestaque;
  final Color sucesso;
  final Color alerta;
  final Color erro;

  /// Categorias de conteudo na agenda (nao entram na regra 60/30/10).
  final Color flashcard;
  final Color caderno;
  final Color simulado;
  final Color revisao;

  static const claro = CronosCores(
    superficie: AppBrand.mist,
    cabecalho: AppBrand.graphite,
    onCabecalho: Colors.white,
    marca: AppBrand.blue,
    onMarca: Colors.white,
    destaque: AppBrand.lime,
    onDestaque: AppBrand.onLime,
    realce: Color(0xFF4D7C0F),
    sucesso: AppBrand.emerald,
    alerta: Color(0xFFB45309),
    erro: Color(0xFFB91C1C),
    flashcard: Color(0xFF0F766E),
    caderno: Color(0xFFC2410C),
    simulado: Color(0xFF7C3AED),
    revisao: Color(0xFF0891B2),
  );

  static const escuro = CronosCores(
    superficie: Color(0xFF0C0C0E),
    cabecalho: AppBrand.graphiteDark,
    onCabecalho: Colors.white,
    marca: AppBrand.blueSoft,
    onMarca: Color(0xFF0C0C0E),
    destaque: AppBrand.limeSoft,
    onDestaque: AppBrand.onLime,
    realce: AppBrand.limeSoft,
    sucesso: Color(0xFF34D399),
    alerta: Color(0xFFFBBF24),
    erro: Color(0xFFF87171),
    flashcard: Color(0xFF2DD4BF),
    caderno: Color(0xFFFB923C),
    simulado: Color(0xFFA78BFA),
    revisao: Color(0xFF22D3EE),
  );

  @override
  CronosCores copyWith({
    Color? superficie,
    Color? cabecalho,
    Color? onCabecalho,
    Color? marca,
    Color? onMarca,
    Color? destaque,
    Color? onDestaque,
    Color? realce,
    Color? sucesso,
    Color? alerta,
    Color? erro,
    Color? flashcard,
    Color? caderno,
    Color? simulado,
    Color? revisao,
  }) => CronosCores(
    superficie: superficie ?? this.superficie,
    cabecalho: cabecalho ?? this.cabecalho,
    onCabecalho: onCabecalho ?? this.onCabecalho,
    marca: marca ?? this.marca,
    onMarca: onMarca ?? this.onMarca,
    destaque: destaque ?? this.destaque,
    onDestaque: onDestaque ?? this.onDestaque,
    realce: realce ?? this.realce,
    sucesso: sucesso ?? this.sucesso,
    alerta: alerta ?? this.alerta,
    erro: erro ?? this.erro,
    flashcard: flashcard ?? this.flashcard,
    caderno: caderno ?? this.caderno,
    simulado: simulado ?? this.simulado,
    revisao: revisao ?? this.revisao,
  );

  @override
  CronosCores lerp(ThemeExtension<CronosCores>? other, double t) {
    if (other is! CronosCores) return this;
    return CronosCores(
      superficie: Color.lerp(superficie, other.superficie, t)!,
      cabecalho: Color.lerp(cabecalho, other.cabecalho, t)!,
      onCabecalho: Color.lerp(onCabecalho, other.onCabecalho, t)!,
      marca: Color.lerp(marca, other.marca, t)!,
      onMarca: Color.lerp(onMarca, other.onMarca, t)!,
      destaque: Color.lerp(destaque, other.destaque, t)!,
      onDestaque: Color.lerp(onDestaque, other.onDestaque, t)!,
      realce: Color.lerp(realce, other.realce, t)!,
      sucesso: Color.lerp(sucesso, other.sucesso, t)!,
      alerta: Color.lerp(alerta, other.alerta, t)!,
      erro: Color.lerp(erro, other.erro, t)!,
      flashcard: Color.lerp(flashcard, other.flashcard, t)!,
      caderno: Color.lerp(caderno, other.caderno, t)!,
      simulado: Color.lerp(simulado, other.simulado, t)!,
      revisao: Color.lerp(revisao, other.revisao, t)!,
    );
  }
}

extension CronosCoresContexto on BuildContext {
  /// Papeis de cor do tema atual (cai no tema claro se nao houver extensao).
  CronosCores get cores =>
      Theme.of(this).extension<CronosCores>() ?? CronosCores.claro;
}

/// Tema "Grafite": neutros frios, cabecalho grafite, azul de marca e lima de destaque.
class AppTheme {
  AppTheme._();

  static ThemeData get light => _tema(Brightness.light);

  static ThemeData get dark => _tema(Brightness.dark);

  static ThemeData _tema(Brightness brilho) {
    final claro = brilho == Brightness.light;
    final cartao = claro ? Colors.white : AppBrand.graphiteDark;
    final texto = claro ? AppBrand.graphite : const Color(0xFFF4F4F5);
    final borda = claro ? AppBrand.border : const Color(0xFF2A2A2F);
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: AppBrand.blue,
          brightness: brilho,
        ).copyWith(
          primary: claro ? AppBrand.blue : AppBrand.blueSoft,
          onPrimary: claro ? Colors.white : const Color(0xFF0C0C0E),
          secondary: claro ? AppBrand.lime : AppBrand.limeSoft,
          onSecondary: AppBrand.onLime,
          surface: cartao,
          onSurface: texto,
          onSurfaceVariant: claro ? AppBrand.muted : const Color(0xFFA1A1AA),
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
      scaffoldBackgroundColor: claro ? AppBrand.mist : const Color(0xFF0C0C0E),
      primaryColor: colorScheme.primary,
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final plataforma in TargetPlatform.values)
            plataforma: const TransicaoProfundidade(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: claro ? AppBrand.graphite : AppBrand.graphiteDark,
        foregroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      // As abas do app ficam sobre a barra grafite.
      tabBarTheme: TabBarThemeData(
        labelColor: Colors.white,
        unselectedLabelColor: const Color(0xCCFFFFFF),
        indicatorColor: claro ? AppBrand.lime : AppBrand.limeSoft,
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
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: claro ? AppBrand.lime : AppBrand.limeSoft,
        foregroundColor: AppBrand.onLime,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: claro ? AppBrand.graphite : const Color(0xFF26262B),
        contentTextStyle: const TextStyle(color: Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      textTheme: base.textTheme.apply(bodyColor: texto, displayColor: texto),
    );
  }
}

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'ui/transicao_profundidade.dart';

class AppBrand {
  AppBrand._();

  static const name = 'Cronos Edital';
  static const tagline = 'Organize seu edital. Evolua seus estudos.';

  /// Indigo profundo (texto no claro, menu lateral).
  static const ink = Color(0xFF1E1B4B);

  /// Cabecalho (AppBar, cartao "Hoje") nos temas claro e escuro.
  static const header = Color(0xFF4338CA);
  static const headerDark = Color(0xFF312E81);

  /// Indigo de marca (progresso, links, selecao).
  static const indigo = Color(0xFF4F46E5);
  static const indigoSoft = Color(0xFF818CF8);

  /// Ambar de destaque (acao principal, aba ativa). Nunca como texto no claro.
  static const amber = Color(0xFFF59E0B);
  static const amberSoft = Color(0xFFFBBF24);
  static const onAmber = Color(0xFF1E1B4B);

  static const emerald = Color(0xFF059669);
  static const mist = Color(0xFFF7F7FB);
  static const border = Color(0xFFE6E6F2);
  static const muted = Color(0xFF64648A);

  static const nightBg = Color(0xFF0F0E1F);
  static const nightCard = Color(0xFF1A1938);
  static const nightBorder = Color(0xFF2D2C57);
  static const nightText = Color(0xFFEEF0FF);
  static const nightMuted = Color(0xFFA5A8D6);
}

/// Papeis de cor do app (regra 60/30/10).
///
/// - 60% neutro: [superficie] (fundo, cartoes, listas, texto).
/// - 30% marca: [cabecalho] (indigo: AppBar, cartao Hoje) e [marca]
///   (indigo vivo: progresso, aneis, links).
/// - 10% destaque: [destaque] (ambar: acao principal, aba ativa). Para icone ou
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
    cabecalho: AppBrand.header,
    onCabecalho: Colors.white,
    marca: AppBrand.indigo,
    onMarca: Colors.white,
    destaque: AppBrand.amber,
    onDestaque: AppBrand.onAmber,
    realce: Color(0xFFA16207),
    sucesso: AppBrand.emerald,
    alerta: Color(0xFFB45309),
    erro: Color(0xFFB91C1C),
    flashcard: Color(0xFF0F766E),
    caderno: Color(0xFFC2410C),
    simulado: Color(0xFFC026D3),
    revisao: Color(0xFF0891B2),
  );

  static const escuro = CronosCores(
    superficie: AppBrand.nightBg,
    cabecalho: AppBrand.headerDark,
    onCabecalho: Colors.white,
    marca: AppBrand.indigoSoft,
    onMarca: AppBrand.nightBg,
    destaque: AppBrand.amberSoft,
    onDestaque: AppBrand.onAmber,
    realce: AppBrand.amberSoft,
    sucesso: Color(0xFF34D399),
    alerta: Color(0xFFFBBF24),
    erro: Color(0xFFF87171),
    flashcard: Color(0xFF2DD4BF),
    caderno: Color(0xFFFB923C),
    simulado: Color(0xFFE879F9),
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

/// Tema "Indigo e Ambar": neutros levemente arroxeados, cabecalho indigo e ambar de destaque.
class AppTheme {
  AppTheme._();

  static ThemeData get light => _tema(Brightness.light);

  static ThemeData get dark => _tema(Brightness.dark);

  static ThemeData _tema(Brightness brilho) {
    final claro = brilho == Brightness.light;
    final cartao = claro ? Colors.white : AppBrand.nightCard;
    final texto = claro ? AppBrand.ink : AppBrand.nightText;
    final borda = claro ? AppBrand.border : AppBrand.nightBorder;
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: AppBrand.indigo,
          brightness: brilho,
        ).copyWith(
          primary: claro ? AppBrand.indigo : AppBrand.indigoSoft,
          onPrimary: claro ? Colors.white : AppBrand.nightBg,
          secondary: claro ? AppBrand.amber : AppBrand.amberSoft,
          onSecondary: AppBrand.onAmber,
          surface: cartao,
          onSurface: texto,
          onSurfaceVariant: claro ? AppBrand.muted : AppBrand.nightMuted,
          outlineVariant: borda,
        );
    final botao = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
    );
    const espacoBotao = EdgeInsets.symmetric(horizontal: 20, vertical: 16);
    final base = claro ? ThemeData.light() : ThemeData.dark();

    return ThemeData(
      useMaterial3: true,
      // Na web a fonte vem embutida (ver pubspec.yaml); nas demais plataformas
      // o app segue com a fonte padrão do sistema.
      fontFamily: kIsWeb ? 'Roboto' : null,
      brightness: brilho,
      colorScheme: colorScheme,
      extensions: [claro ? CronosCores.claro : CronosCores.escuro],
      scaffoldBackgroundColor: claro ? AppBrand.mist : AppBrand.nightBg,
      primaryColor: colorScheme.primary,
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final plataforma in TargetPlatform.values)
            plataforma: const TransicaoProfundidade(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: claro ? AppBrand.header : AppBrand.headerDark,
        foregroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      // As abas do app ficam sobre a barra indigo.
      tabBarTheme: TabBarThemeData(
        labelColor: Colors.white,
        unselectedLabelColor: const Color(0xCCFFFFFF),
        indicatorColor: claro ? AppBrand.amber : AppBrand.amberSoft,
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
        backgroundColor: claro ? AppBrand.amber : AppBrand.amberSoft,
        foregroundColor: AppBrand.onAmber,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: claro ? AppBrand.ink : const Color(0xFF26254A),
        contentTextStyle: const TextStyle(color: Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      textTheme: base.textTheme.apply(bodyColor: texto, displayColor: texto),
    );
  }
}

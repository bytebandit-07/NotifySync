import 'package:flutter/material.dart';

/// Semantic Bento design tokens supporting both Dark Obsidian and Light
/// Alabaster/Ceramic modes cleanly via [ThemeExtension].
@immutable
class BentoColors extends ThemeExtension<BentoColors> {
  final bool isDark;
  final Color bg;
  final Color card;
  final Color cardAlt;
  final Color cardInput;
  final Color border;
  final Color divider;
  final Color textPrimary;
  final Color textSecondary;
  final Color dim;
  final Color logoColor;
  final Color unlitBar;
  final Color trayBg;
  final Color trayStroke;
  final Color green;
  final Color lime;
  final Color blue;
  final Color blueBright;
  final Color pink;
  final Color purple;
  final Color cyan;
  final Color amber;
  final Color red;
  final double glowMult;
  final List<BoxShadow> cardShadows;

  const BentoColors({
    required this.isDark,
    required this.bg,
    required this.card,
    required this.cardAlt,
    required this.cardInput,
    required this.border,
    required this.divider,
    required this.textPrimary,
    required this.textSecondary,
    required this.dim,
    required this.logoColor,
    required this.unlitBar,
    required this.trayBg,
    required this.trayStroke,
    required this.green,
    required this.lime,
    required this.blue,
    required this.blueBright,
    required this.pink,
    required this.purple,
    required this.cyan,
    required this.amber,
    required this.red,
    required this.glowMult,
    required this.cardShadows,
  });

  static const BentoColors dark = BentoColors(
    isDark: true,
    bg: Color(0xFF0E1015),
    card: Color(0xFF14171E),
    cardAlt: Color(0xFF181C24),
    cardInput: Color(0xFF0F1218),
    border: Color(0xFF242A37),
    divider: Color(0xFF222836),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFF838C9E),
    dim: Color(0xFF525B6D),
    logoColor: Color(0xFFFFFFFF),
    unlitBar: Color(0xFF191D26),
    trayBg: Color(0xFF0D1014),
    trayStroke: Color(0xFF2D3440),
    green: Color(0xFF35E067),
    lime: Color(0xFFC4FF45),
    blue: Color(0xFF3B82F6),
    blueBright: Color(0xFF60A5FA),
    pink: Color(0xFFFF4D7E),
    purple: Color(0xFF8B5CF6),
    cyan: Color(0xFF22D3EE),
    amber: Color(0xFFF59E0B),
    red: Color(0xFFEF4444),
    glowMult: 1.0,
    cardShadows: [],
  );

  static const BentoColors light = BentoColors(
    isDark: false,
    bg: Color(0xFFF4F6FA),
    card: Color(0xFFFFFFFF),
    cardAlt: Color(0xFFF0F4F9),
    cardInput: Color(0xFFEFF3F8),
    border: Color(0xFFE1E7F0),
    divider: Color(0xFFE8EDF5),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF64748B),
    dim: Color(0xFF64748B),
    logoColor: Color(0xFF0F172A),
    unlitBar: Color(0xFFD5DFEC),
    trayBg: Color(0xFFE9EEF6),
    trayStroke: Color(0xFFCBD5E1),
    green: Color(0xFF16A34A),
    lime: Color(0xFF65A30D),
    blue: Color(0xFF2563EB),
    blueBright: Color(0xFF3B82F6),
    pink: Color(0xFFE11D62),
    purple: Color(0xFF7C3AED),
    cyan: Color(0xFF0891B2),
    amber: Color(0xFFD97706),
    red: Color(0xFFDC2626),
    glowMult: 0.38,
    cardShadows: [
      BoxShadow(
        color: Color(0x0F0F172A),
        blurRadius: 16,
        offset: Offset(0, 6),
      ),
    ],
  );

  @override
  BentoColors copyWith({
    bool? isDark,
    Color? bg,
    Color? card,
    Color? cardAlt,
    Color? cardInput,
    Color? border,
    Color? divider,
    Color? textPrimary,
    Color? textSecondary,
    Color? dim,
    Color? logoColor,
    Color? unlitBar,
    Color? trayBg,
    Color? trayStroke,
    Color? green,
    Color? lime,
    Color? blue,
    Color? blueBright,
    Color? pink,
    Color? purple,
    Color? cyan,
    Color? amber,
    Color? red,
    double? glowMult,
    List<BoxShadow>? cardShadows,
  }) {
    return BentoColors(
      isDark: isDark ?? this.isDark,
      bg: bg ?? this.bg,
      card: card ?? this.card,
      cardAlt: cardAlt ?? this.cardAlt,
      cardInput: cardInput ?? this.cardInput,
      border: border ?? this.border,
      divider: divider ?? this.divider,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      dim: dim ?? this.dim,
      logoColor: logoColor ?? this.logoColor,
      unlitBar: unlitBar ?? this.unlitBar,
      trayBg: trayBg ?? this.trayBg,
      trayStroke: trayStroke ?? this.trayStroke,
      green: green ?? this.green,
      lime: lime ?? this.lime,
      blue: blue ?? this.blue,
      blueBright: blueBright ?? this.blueBright,
      pink: pink ?? this.pink,
      purple: purple ?? this.purple,
      cyan: cyan ?? this.cyan,
      amber: amber ?? this.amber,
      red: red ?? this.red,
      glowMult: glowMult ?? this.glowMult,
      cardShadows: cardShadows ?? this.cardShadows,
    );
  }

  @override
  BentoColors lerp(ThemeExtension<BentoColors>? other, double t) {
    if (other is! BentoColors) return this;
    return BentoColors(
      isDark: t < 0.5 ? isDark : other.isDark,
      bg: Color.lerp(bg, other.bg, t)!,
      card: Color.lerp(card, other.card, t)!,
      cardAlt: Color.lerp(cardAlt, other.cardAlt, t)!,
      cardInput: Color.lerp(cardInput, other.cardInput, t)!,
      border: Color.lerp(border, other.border, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      dim: Color.lerp(dim, other.dim, t)!,
      logoColor: Color.lerp(logoColor, other.logoColor, t)!,
      unlitBar: Color.lerp(unlitBar, other.unlitBar, t)!,
      trayBg: Color.lerp(trayBg, other.trayBg, t)!,
      trayStroke: Color.lerp(trayStroke, other.trayStroke, t)!,
      green: Color.lerp(green, other.green, t)!,
      lime: Color.lerp(lime, other.lime, t)!,
      blue: Color.lerp(blue, other.blue, t)!,
      blueBright: Color.lerp(blueBright, other.blueBright, t)!,
      pink: Color.lerp(pink, other.pink, t)!,
      purple: Color.lerp(purple, other.purple, t)!,
      cyan: Color.lerp(cyan, other.cyan, t)!,
      amber: Color.lerp(amber, other.amber, t)!,
      red: Color.lerp(red, other.red, t)!,
      glowMult: glowMult + (other.glowMult - glowMult) * t,
      cardShadows: t < 0.5 ? cardShadows : other.cardShadows,
    );
  }
}

extension BentoThemeX on BuildContext {
  BentoColors get bento {
    final ext = Theme.of(this).extension<BentoColors>();
    if (ext != null) return ext;
    return Theme.of(this).brightness == Brightness.light
        ? BentoColors.light
        : BentoColors.dark;
  }
}

class AppTheme {
  AppTheme._();

  // Backwards-compatible static Dark Obsidian Bento constants
  static const Color canvas = Color(0xFF08090C);
  static const Color bg = Color(0xFF0E1015);
  static const Color card = Color(0xFF14171E);
  static const Color cardAlt = Color(0xFF181C24);
  static const Color cardHover = Color(0xFF1C212B);
  static const Color border = Color(0xFF242A37);
  static const Color borderSoft = Color(0xFF1F2430);

  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF838C9E);
  static const Color dim = Color(0xFF525B6D);

  static const Color iceTop = Color(0xFFF1F6FC);
  static const Color iceBot = Color(0xFFD4E1EE);
  static const Color iceText = Color(0xFF0E1015);
  static const Color iceSub = Color(0xFF475569);

  static const Color pink = Color(0xFFFF4D7E);
  static const Color pinkSoft = Color(0xFFF43F8E);
  static const Color pinkGlow = Color(0xFFFF3B7F);
  static const Color blue = Color(0xFF3B82F6);
  static const Color blueBright = Color(0xFF60A5FA);
  static const Color purple = Color(0xFFA855F7);
  static const Color purpleSoft = Color(0xFF8B5CF6);
  static const Color cyan = Color(0xFF22D3EE);
  static const Color lime = Color(0xFFC4FF45);
  static const Color green = Color(0xFF35E067);
  static const Color greenDark = Color(0xFF1CA84B);
  static const Color amber = Color(0xFFF59E0B);
  static const Color orange = Color(0xFFF97316);
  static const Color red = Color(0xFFEF4444);
  static const Color redSoft = Color(0xFFFF5E63);

  static const Color black = canvas;
  static const Color surface = bg;
  static const Color cardElevated = cardAlt;
  static const Color electricBlue = blue;
  static const Color neonYellow = amber;
  static const Color onlineGreen = green;
  static const Color errorRed = red;
  static const Color divider = border;

  static ThemeData get darkTheme => _buildTheme(BentoColors.dark);
  static ThemeData get lightTheme => _buildTheme(BentoColors.light);

  static ThemeData _buildTheme(BentoColors b) {
    final brightness = b.isDark ? Brightness.dark : Brightness.light;
    final colorScheme = b.isDark
        ? ColorScheme.dark(
            primary: b.blue,
            onPrimary: Colors.white,
            secondary: b.green,
            onSecondary: const Color(0xFF07140B),
            tertiary: b.pink,
            onTertiary: Colors.white,
            surface: b.bg,
            onSurface: b.textPrimary,
            error: b.red,
            onError: Colors.white,
            surfaceContainerLowest: canvas,
            surfaceContainerLow: b.bg,
            surfaceContainer: b.card,
            surfaceContainerHigh: b.cardAlt,
            outline: b.border,
            outlineVariant: b.divider,
          )
        : ColorScheme.light(
            primary: b.blue,
            onPrimary: Colors.white,
            secondary: b.green,
            onSecondary: Colors.white,
            tertiary: b.pink,
            onTertiary: Colors.white,
            surface: b.bg,
            onSurface: b.textPrimary,
            error: b.red,
            onError: Colors.white,
            surfaceContainerLowest: b.card,
            surfaceContainerLow: b.bg,
            surfaceContainer: b.card,
            surfaceContainerHigh: b.cardAlt,
            outline: b.border,
            outlineVariant: b.divider,
          );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      extensions: [b],
      scaffoldBackgroundColor: b.bg,
      primaryColor: b.blue,
      dividerColor: b.divider,
      cardTheme: CardThemeData(
        color: b.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: b.border, width: 1),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: b.bg,
        foregroundColor: b.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: b.textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: b.card,
        surfaceTintColor: Colors.transparent,
        indicatorColor: b.blue.withValues(alpha: 0.16),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: b.blueBright, size: 22);
          }
          return IconThemeData(color: b.textSecondary, size: 22);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(
              color: b.textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            );
          }
          return TextStyle(
            color: b.textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: b.cardInput,
        hintStyle: TextStyle(color: b.textSecondary, fontSize: 13),
        labelStyle: TextStyle(color: b.textSecondary, fontSize: 13),
        prefixIconColor: b.textSecondary,
        suffixIconColor: b.textSecondary,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: b.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: b.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: b.blue, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: b.red),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: b.blue,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: b.textPrimary,
          backgroundColor: b.cardAlt,
          side: BorderSide(color: b.border),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: b.blueBright,
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return b.isDark ? const Color(0xFF647084) : Colors.white;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return b.blue;
          return b.isDark ? const Color(0xFF1F2430) : const Color(0xFFE2E8F0);
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return b.blueBright.withValues(alpha: 0.45);
          }
          return b.isDark ? const Color(0xFF303848) : const Color(0xFFCBD5E1);
        }),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: b.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: b.border),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: b.isDark ? b.cardAlt : b.textPrimary,
        contentTextStyle: TextStyle(
          color: b.isDark ? b.textPrimary : Colors.white,
          fontSize: 13,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: b.border),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: b.divider,
        thickness: 1,
        space: 1,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: b.textSecondary,
        textColor: b.textPrimary,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
    );
  }
}

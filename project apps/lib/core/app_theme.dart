import 'package:flutter/material.dart';

class AppColors {
  static const lime = Color(0xFFC9F73A);
  static const onLime = Color(0xFF131A0A);
  static const danger = Color(0xFFFF5A5F);
}

/// Dark olive + lime palette taken from the supplied design.
class Palette {
  final bool isDark;
  final Color bg, glow, card, cardHigh, outline, text, muted, accent;
  const Palette({
    required this.isDark,
    required this.bg,
    required this.glow,
    required this.card,
    required this.cardHigh,
    required this.outline,
    required this.text,
    required this.muted,
    required this.accent,
  });

  static const darkP = Palette(
    isDark: true,
    bg: Color(0xFF0B1007),
    glow: Color(0xFF2A3A10),
    card: Color(0xFF151B0F),
    cardHigh: Color(0xFF1E2616),
    outline: Color(0xFF2B3520),
    text: Color(0xFFF2F6EA),
    muted: Color(0xFF93A083),
    accent: AppColors.lime,
  );

  static const lightP = Palette(
    isDark: false,
    bg: Color(0xFFF3F7EA),
    glow: Color(0xFFDDEBB0),
    card: Color(0xFFFFFFFF),
    cardHigh: Color(0xFFE9F0D8),
    outline: Color(0xFFD5DEC0),
    text: Color(0xFF131A0A),
    muted: Color(0xFF627052),
    accent: Color(0xFF46650A),
  );

  static Palette of(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark ? darkP : lightP;
}

class AppTheme {
  static ThemeData get dark => _build(Palette.darkP);
  static ThemeData get light => _build(Palette.lightP);

  static ThemeData _build(Palette p) {
    final b = p.isDark ? Brightness.dark : Brightness.light;
    final scheme = ColorScheme.fromSeed(seedColor: AppColors.lime, brightness: b).copyWith(
      primary: p.accent,
      onPrimary: p.isDark ? AppColors.onLime : Colors.white,
      surface: p.card,
      onSurface: p.text,
      outline: p.outline,
      error: AppColors.danger,
    );
    final base = (p.isDark ? ThemeData.dark() : ThemeData.light()).textTheme;
    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.bg,
      textTheme: base.apply(bodyColor: p.text, displayColor: p.text),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.lime,
          foregroundColor: AppColors.onLime,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.text,
          side: BorderSide(color: p.outline),
          shape: const StadiumBorder(),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.cardHigh,
        contentTextStyle: TextStyle(color: p.text),
      ),
    );
  }
}

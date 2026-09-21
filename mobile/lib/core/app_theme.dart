import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Central theme definition so light/dark mode stay consistent everywhere,
/// rather than each screen picking its own colors. The dark scheme's exact
/// colors are hand-picked to match the CP1 prototype reference (Fig 3.33)
/// rather than derived from a single seed, since that reference uses a
/// deliberately narrow, specific palette (mint-green buttons with black
/// text, near-black surfaces, a light "inverse" pill for the selected tab).
class AppTheme {
  static const seed = Color(0xFF16A34A);

  static ThemeData light = _buildLight();
  static ThemeData dark = _buildDark();

  static ThemeData _buildLight() {
    final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.light);
    return _finish(scheme);
  }

  static ThemeData _buildDark() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFF6EE787), // mint-green button fill
      onPrimary: Colors.black,
      secondary: Color(0xFF6EE787),
      onSecondary: Colors.black,
      error: Color(0xFFE57373),
      onError: Colors.black,
      surface: Color(0xFF0A0F0D), // near-black background
      onSurface: Colors.white,
      surfaceContainerHighest: Color(0xFF161D1B), // filled input/button boxes
      onSurfaceVariant: Color(0xFF8FA396), // muted labels/tagline
      outline: Color(0xFF2A322F),
      outlineVariant: Color(0xFF2A322F),
      inverseSurface: Color(0xFFF2F2ED), // light pill for the selected tab
      onInverseSurface: Colors.black,
      errorContainer: Color(0xFF3A2222),
      onErrorContainer: Color(0xFFFFB4AB),
    );
    return _finish(scheme, linkColor: const Color(0xFF6EA8DC));
  }

  static ThemeData _finish(ColorScheme scheme, {Color? linkColor}) {
    final base = ThemeData(colorScheme: scheme, useMaterial3: true);
    final textTheme = GoogleFonts.plusJakartaSansTextTheme(base.textTheme).apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    );
    return base.copyWith(
      textTheme: textTheme,
      scaffoldBackgroundColor: scheme.surface,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        hintStyle: TextStyle(color: scheme.onSurfaceVariant.withValues(alpha: 0.7)),
        labelStyle: TextStyle(color: scheme.onSurfaceVariant),
        floatingLabelBehavior: FloatingLabelBehavior.never,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.error, width: 1.2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          minimumSize: const Size.fromHeight(56),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: linkColor ?? scheme.primary),
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant),
    );
  }
}

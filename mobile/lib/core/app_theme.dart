import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Shared with the `AnimatedTheme` in main.dart so the whole app — buttons
/// included — cross-fades color-theme switches at exactly the same speed.
const themeTransitionDuration = Duration(milliseconds: 400);

class AppTheme {
  static const defaultAccent = Color(0xFF16A34A);

  static ThemeData light([Color accent = defaultAccent]) =>
      _buildLight(accent);
  static ThemeData dark([Color accent = defaultAccent]) => _buildDark(accent);

  static ThemeData _buildLight(Color accent) {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: Brightness.light,
    );
    return _finish(scheme);
  }

  /// Dark mode hand-tunes everything except the accent itself, which is
  /// brightened toward white so any chosen color stays legible against the
  /// near-black background — the same relationship the original fixed
  /// mint-green primary (#6EE787) had to its light-mode seed (#16A34A).
  static ThemeData _buildDark(Color accent) {
    final brightAccent = Color.lerp(accent, Colors.white, 0.35)!;
    final onAccent =
        ThemeData.estimateBrightnessForColor(brightAccent) == Brightness.dark
        ? Colors.white
        : Colors.black;
    final scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: brightAccent,
      onPrimary: onAccent,
      secondary: brightAccent,
      onSecondary: onAccent,
      error: const Color(0xFFE57373),
      onError: Colors.black,
      surface: const Color(0xFF0A0F0D), // near-black background
      onSurface: Colors.white,
      surfaceContainerHighest: const Color(
        0xFF161D1B,
      ), // filled input/button boxes
      onSurfaceVariant: const Color(0xFF8FA396), // muted labels/tagline
      outline: const Color(0xFF2A322F),
      outlineVariant: const Color(0xFF2A322F),
      inverseSurface: const Color(0xFFF2F2ED), // light pill for selected tab
      onInverseSurface: Colors.black,
      errorContainer: const Color(0xFF3A2222),
      onErrorContainer: const Color(0xFFFFB4AB),
    );
    return _finish(scheme, linkColor: const Color(0xFF6EA8DC));
  }

  static ThemeData _finish(ColorScheme scheme, {Color? linkColor}) {
    final base = ThemeData(colorScheme: scheme, useMaterial3: true);
    final textTheme = GoogleFonts.plusJakartaSansTextTheme(
      base.textTheme,
    ).apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);
    return base.copyWith(
      textTheme: textTheme,
      scaffoldBackgroundColor: scheme.surface,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        hintStyle: TextStyle(
          color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
        ),
        labelStyle: TextStyle(color: scheme.onSurfaceVariant),
        floatingLabelBehavior: FloatingLabelBehavior.never,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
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
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          animationDuration: themeTransitionDuration,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          animationDuration: themeTransitionDuration,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          animationDuration: themeTransitionDuration,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: linkColor ?? scheme.primary,
          animationDuration: themeTransitionDuration,
        ),
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant),
    );
  }
}

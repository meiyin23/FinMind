import 'package:flutter/material.dart';

const themeTransitionDuration = Duration(milliseconds: 400);

class AppTheme {
  static const defaultAccent = Color(0xFF16A34A);

  static ThemeData light([Color accent = defaultAccent]) => _buildLight(accent);
  static ThemeData dark([Color accent = defaultAccent]) => _buildDark(accent);

  static ThemeData _buildLight(Color accent) {
    if (isAchromatic(accent)) return _buildLightNeutral(accent);
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: Brightness.light,
    );
    return _finish(scheme);
  }

  static ThemeData _buildLightNeutral(Color accent) {
    final onAccent =
        ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
        ? Colors.white
        : Colors.black;
    final scheme = ColorScheme(
      brightness: Brightness.light,
      primary: accent,
      onPrimary: onAccent,
      secondary: accent,
      onSecondary: onAccent,
      error: const Color(0xFFB3261E),
      onError: Colors.white,
      errorContainer: const Color(0xFFF9DEDC),
      onErrorContainer: const Color(0xFF410E0B),
      surface: const Color(0xFFFAFAFA),
      onSurface: Colors.black,
      surfaceContainerHighest: const Color(0xFFF0F0F0),
      onSurfaceVariant: const Color(0xFF6B6B6B),
      outline: const Color(0xFFD6D6D6),
      outlineVariant: const Color(0xFFE4E4E4),
      inverseSurface: const Color(0xFF2B2B2B),
      onInverseSurface: Colors.white,
    );
    return _finish(scheme);
  }

  static bool isAchromatic(Color color) {
    final channels = [color.r, color.g, color.b];
    final maxc = channels.reduce((a, b) => a > b ? a : b);
    final minc = channels.reduce((a, b) => a < b ? a : b);
    return (maxc - minc) < 0.05;
  }

  static bool colorsClash(Color a, Color b) =>
      (a.computeLuminance() - b.computeLuminance()).abs() < 0.12;

  static bool needsContrastBorder(ColorScheme scheme) =>
      colorsClash(scheme.primary, scheme.surface);

  static Color accentOnSurface(ColorScheme scheme) =>
      needsContrastBorder(scheme) ? scheme.onSurface : scheme.primary;

  static ThemeData _buildDark(Color accent) {
    final brightAccent = isAchromatic(accent)
        ? accent
        : Color.lerp(accent, Colors.white, 0.35)!;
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

  static const _sfProText = '.SF Pro Text';
  static const _sfProDisplay = '.SF Pro Display';

  static ThemeData _finish(ColorScheme scheme, {Color? linkColor}) {
    final safeAccent = accentOnSurface(scheme);
    final base = ThemeData(colorScheme: scheme, useMaterial3: true);
    final sfProTextTheme = base.textTheme.apply(
      fontFamily: _sfProText,
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    );
    final textTheme = sfProTextTheme.copyWith(
      displayLarge: sfProTextTheme.displayLarge?.copyWith(
        fontFamily: _sfProDisplay,
      ),
      displayMedium: sfProTextTheme.displayMedium?.copyWith(
        fontFamily: _sfProDisplay,
      ),
      displaySmall: sfProTextTheme.displaySmall?.copyWith(
        fontFamily: _sfProDisplay,
      ),
      headlineLarge: sfProTextTheme.headlineLarge?.copyWith(
        fontFamily: _sfProDisplay,
      ),
      headlineMedium: sfProTextTheme.headlineMedium?.copyWith(
        fontFamily: _sfProDisplay,
      ),
      headlineSmall: sfProTextTheme.headlineSmall?.copyWith(
        fontFamily: _sfProDisplay,
      ),
      titleLarge: sfProTextTheme.titleLarge?.copyWith(
        fontFamily: _sfProDisplay,
      ),
    );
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
          borderSide: BorderSide(color: safeAccent, width: 1.5),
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
            side: needsContrastBorder(scheme)
                ? BorderSide(color: scheme.onSurface, width: 1.2)
                : BorderSide.none,
          ),
          textStyle: textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          animationDuration: themeTransitionDuration,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: safeAccent,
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
          foregroundColor: linkColor ?? safeAccent,
          animationDuration: themeTransitionDuration,
        ),
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant),
      tabBarTheme: TabBarThemeData(
        labelColor: safeAccent,
        unselectedLabelColor: scheme.onSurfaceVariant,
        indicatorColor: safeAccent,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: safeAccent),
      checkboxTheme: CheckboxThemeData(
        side: needsContrastBorder(scheme)
            ? BorderSide(color: scheme.onSurface, width: 1.5)
            : null,
      ),
      switchTheme: SwitchThemeData(
        trackOutlineColor: needsContrastBorder(scheme)
            ? WidgetStateProperty.all(scheme.onSurface)
            : null,
      ),
    );
  }
}

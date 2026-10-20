import 'package:flutter/material.dart';

import '../../core/accent_colors.dart';
import '../../core/app_theme.dart';
import '../../core/text_scale.dart';
import '../auth/auth_repository.dart';

class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final authRepository = AuthRepository();

    return Scaffold(
      appBar: AppBar(title: const Text('Appearance')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            Text(
              'THEME MODE',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 10),
            StreamBuilder<ThemeMode>(
              stream: authRepository.themeModeStream(),
              builder: (context, snapshot) {
                final mode = snapshot.data ?? ThemeMode.system;
                return SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.system,
                      label: Text('System'),
                      icon: Icon(Icons.brightness_auto),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      label: Text('Light'),
                      icon: Icon(Icons.light_mode),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      label: Text('Dark'),
                      icon: Icon(Icons.dark_mode),
                    ),
                  ],
                  selected: {mode},
                  onSelectionChanged: (selection) =>
                      authRepository.setThemeMode(selection.first),
                );
              },
            ),
            const SizedBox(height: 28),
            StreamBuilder<String>(
              stream: authRepository.accentColorKeyStream(),
              builder: (context, snapshot) {
                final selectedKey = snapshot.data ?? 'green';
                return Row(
                  children: [
                    Text(
                      'ACCENT COLOR',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      accentLabelFromKey(selectedKey),
                      style: TextStyle(
                        color: AppTheme.accentOnSurface(scheme),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16),
              ),
              child: StreamBuilder<String>(
                stream: authRepository.accentColorKeyStream(),
                builder: (context, snapshot) {
                  final selectedKey = snapshot.data ?? 'green';
                  final selectedIndex = accentColors
                      .indexWhere((a) => a.key == selectedKey)
                      .clamp(0, accentColors.length - 1);
                  const ringSize = 44.0;
                  return LayoutBuilder(
                    builder: (context, constraints) {
                      final cellWidth =
                          constraints.maxWidth / accentColors.length;
                      return SizedBox(
                        height: ringSize,
                        child: Stack(
                          children: [
                            AnimatedPositioned(
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeOut,
                              left:
                                  selectedIndex * cellWidth +
                                  (cellWidth - ringSize) / 2,
                              top: 0,
                              width: ringSize,
                              height: ringSize,
                              child: Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: scheme.onSurface,
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                            Row(
                              children: [
                                for (final accent in accentColors)
                                  SizedBox(
                                    width: cellWidth,
                                    child: Center(
                                      child: _AccentSwatch(
                                        accent: accent,
                                        selected: accent.key == selectedKey,
                                        onTap: () => authRepository
                                            .setAccentColorKey(accent.key),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 28),
            StreamBuilder<String>(
              stream: authRepository.textScaleKeyStream(),
              builder: (context, snapshot) {
                final selectedKey = snapshot.data ?? 'default';
                return Row(
                  children: [
                    Text(
                      'TEXT SIZE',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      textScaleLabelFromKey(selectedKey),
                      style: TextStyle(
                        color: AppTheme.accentOnSurface(scheme),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
            StreamBuilder<String>(
              stream: authRepository.textScaleKeyStream(),
              builder: (context, snapshot) {
                final selectedKey = snapshot.data ?? 'default';
                return Row(
                  children: [
                    for (final option in textScaleOptions)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: _TextSizeOption(
                            option: option,
                            selected: option.key == selectedKey,
                            onTap: () =>
                                authRepository.setTextScaleKey(option.key),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TextSizeOption extends StatelessWidget {
  final TextScaleOption option;
  final bool selected;
  final VoidCallback onTap;
  const _TextSizeOption({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selectedColor = AppTheme.accentOnSurface(scheme);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? selectedColor : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Center(
          child: Text(
            'Aa',
            style: TextStyle(
              fontSize: 14 + (option.scale * 10),
              fontWeight: FontWeight.w700,
              color: selected ? selectedColor : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _AccentSwatch extends StatelessWidget {
  final AccentColor accent;
  final bool selected;
  final VoidCallback onTap;
  const _AccentSwatch({
    required this.accent,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final checkColor =
        ThemeData.estimateBrightnessForColor(accent.seed) == Brightness.dark
        ? Colors.white
        : Colors.black;
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: accent.seed,
          shape: BoxShape.circle,
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: selected
            ? Icon(Icons.check_rounded, color: checkColor, size: 18)
            : null,
      ),
    );
  }
}

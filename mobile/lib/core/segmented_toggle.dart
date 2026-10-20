import 'package:flutter/material.dart';

import 'app_theme.dart';

class SegmentedToggle extends StatelessWidget {
  final String leftLabel;
  final String rightLabel;
  final bool isRightSelected;
  final ValueChanged<bool> onChanged;
  final Color? selectedColor;
  final Color? selectedTextColor;

  const SegmentedToggle({
    super.key,
    required this.leftLabel,
    required this.rightLabel,
    required this.isRightSelected,
    required this.onChanged,
    this.selectedColor,
    this.selectedTextColor,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pillColor = selectedColor ?? scheme.inverseSurface;
    final pillTextColor = selectedTextColor ?? scheme.onInverseSurface;
    final pillNeedsBorder = AppTheme.colorsClash(pillColor, scheme.surface);
    return Container(
      height: 52,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final segmentWidth = constraints.maxWidth / 2;
          return Stack(
            children: [
              AnimatedAlign(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                alignment: isRightSelected
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: Container(
                  width: segmentWidth,
                  decoration: BoxDecoration(
                    color: pillColor,
                    borderRadius: BorderRadius.circular(12),
                    border: pillNeedsBorder
                        ? Border.all(color: scheme.onSurface, width: 1.2)
                        : null,
                  ),
                ),
              ),
              Row(
                children: [
                  _Label(
                    label: leftLabel,
                    selected: !isRightSelected,
                    onTap: () => onChanged(false),
                    scheme: scheme,
                    selectedTextColor: pillTextColor,
                  ),
                  _Label(
                    label: rightLabel,
                    selected: isRightSelected,
                    onTap: () => onChanged(true),
                    scheme: scheme,
                    selectedTextColor: pillTextColor,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Label extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final ColorScheme scheme;
  final Color selectedTextColor;
  const _Label({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.scheme,
    required this.selectedTextColor,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 220),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: selected ? selectedTextColor : scheme.onSurfaceVariant,
            ),
            child: Text(label),
          ),
        ),
      ),
    );
  }
}

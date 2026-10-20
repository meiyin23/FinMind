import 'package:flutter/material.dart';

class AccentColor {
  final String key;
  final String label;
  final Color seed;
  const AccentColor(this.key, this.label, this.seed);
}

const accentColors = [
  AccentColor('green', 'Green', Color(0xFF16A34A)),
  AccentColor('blue', 'Blue', Color(0xFF2563EB)),
  AccentColor('rose', 'Rose', Color(0xFFE11D8F)),
  AccentColor('teal', 'Teal', Color(0xFF0D9488)),
  AccentColor('orange', 'Orange', Color(0xFFEA580C)),
  AccentColor('violet', 'Violet', Color(0xFF7C3AED)),
  AccentColor('black', 'Black', Color(0xFF000000)),
  AccentColor('grey', 'Grey', Color(0xFF71717A)),
  AccentColor('white', 'White', Color(0xFFFFFFFF)),
];

Color accentColorFromKey(String? key) {
  for (final a in accentColors) {
    if (a.key == key) return a.seed;
  }
  return accentColors.first.seed;
}

String accentLabelFromKey(String? key) {
  for (final a in accentColors) {
    if (a.key == key) return a.label;
  }
  return accentColors.first.label;
}

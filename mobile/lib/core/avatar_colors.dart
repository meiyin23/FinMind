import 'package:flutter/material.dart';

const avatarColorPalette = [
  Color(0xFF9B7ED8),
  Color(0xFF4CB8A6),
  Color(0xFF7E8CE0),
  Color(0xFFE0805C),
  Color(0xFFE07BA8),
  Color(0xFF5B9BD5),
  Color(0xFFE0A25C),
  Color(0xFFD15CE0),
];

/// Deterministically assigns a color to an identifier (e.g. a member's
/// uid) so the same person always renders with the same color across
/// screens, without needing to store a color choice anywhere.
Color avatarColorFor(String id) {
  final hash = id.codeUnits.fold<int>(0, (sum, c) => sum + c);
  return avatarColorPalette[hash % avatarColorPalette.length];
}

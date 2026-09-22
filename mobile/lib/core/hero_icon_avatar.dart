import 'package:flutter/material.dart';

class HeroIconAvatar extends StatelessWidget {
  final IconData icon;
  final Color background;
  final Color foreground;
  final double size;
  const HeroIconAvatar({
    super.key,
    required this.icon,
    required this.background,
    required this.foreground,
    this.size = 32,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: background, shape: BoxShape.circle),
      child: Icon(icon, color: foreground, size: size * 0.55),
    );
  }
}

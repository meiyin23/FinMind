import 'package:flutter/material.dart';

class AnimatedRM extends StatelessWidget {
  final double value;
  final TextStyle? style;
  final String prefix;
  const AnimatedRM({
    super.key,
    required this.value,
    this.style,
    this.prefix = 'RM ',
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, animatedValue, _) {
        return Text('$prefix${animatedValue.toStringAsFixed(2)}', style: style);
      },
    );
  }
}

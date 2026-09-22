import 'package:flutter/material.dart';

class TapScale extends StatefulWidget {
  final Widget child;
  const TapScale({super.key, required this.child});

  @override
  State<TapScale> createState() => _TapScaleState();
}

class _TapScaleState extends State<TapScale> {
  bool _pressed = false;
  void _setPressed(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    // Listener reacts to raw pointer events rather than competing for the
    // tap gesture itself — a GestureDetector here would fight the child's
    // own InkWell/Chip tap recognizer in the same arena and lose, so the
    // press state would flicker on and off within a frame, invisibly.
    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed ? 0.93 : 1.0,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

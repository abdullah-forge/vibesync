import 'dart:math' as math;

import 'package:flutter/material.dart';

/// One burst of paper confetti. Plays once when it appears; ignores touches.
/// Skipped entirely when the system asks for reduced motion.
class Confetti extends StatefulWidget {
  const Confetti({
    super.key,
    required this.colors,
    this.count = 46,
    this.origin = const Offset(0.5, 0.42),
  });

  final List<Color> colors;
  final int count;

  /// Where the burst starts, as a fraction of the area.
  final Offset origin;

  @override
  State<Confetti> createState() => _ConfettiState();
}

class _Piece {
  _Piece(math.Random r, List<Color> colors)
      : angle = -math.pi / 2 + (r.nextDouble() - 0.5) * 2.3,
        speed = 300 + r.nextDouble() * 560,
        size = 6 + r.nextDouble() * 6,
        spin = (r.nextDouble() - 0.5) * 16,
        phase = r.nextDouble() * math.pi * 2,
        color = colors[r.nextInt(colors.length)];
  final double angle, speed, size, spin, phase;
  final Color color;
}

class _ConfettiState extends State<Confetti> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1900))..forward();
  late final List<_Piece> _pieces = () {
    final r = math.Random(7);
    return [for (var i = 0; i < widget.count; i++) _Piece(r, widget.colors)];
  }();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return const SizedBox.shrink();
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => CustomPaint(
          size: Size.infinite,
          painter: _ConfettiPainter(_pieces, _c.value, widget.origin),
        ),
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.pieces, this.t, this.origin);
  final List<_Piece> pieces;
  final double t; // 0..1
  final Offset origin;

  @override
  void paint(Canvas canvas, Size size) {
    final secs = t * 1.9;
    final ox = size.width * origin.dx, oy = size.height * origin.dy;
    for (final p in pieces) {
      final x = ox + math.cos(p.angle) * p.speed * secs * 0.62;
      final y = oy + math.sin(p.angle) * p.speed * secs * 0.62 + 0.5 * 1500 * secs * secs;
      final fade = t < 0.7 ? 1.0 : (1 - (t - 0.7) / 0.3);
      final paint = Paint()..color = p.color.withValues(alpha: fade.clamp(0.0, 1.0));
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(p.phase + p.spin * secs)
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.52),
            const Radius.circular(1.5),
          ),
          paint,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

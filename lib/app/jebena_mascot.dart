import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';

class JebenaMascot extends StatefulWidget {
  const JebenaMascot({this.size = 160, this.animate = true, super.key});

  final double size;
  final bool animate;

  @override
  State<JebenaMascot> createState() => _JebenaMascotState();
}

class _JebenaMascotState extends State<JebenaMascot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant JebenaMascot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.animate && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => Transform.rotate(
            angle: widget.animate
                ? math.sin(_controller.value * math.pi * 2) * .035
                : 0,
            child: CustomPaint(
              painter: _JebenaPainter(
                phase: widget.animate ? _controller.value : 0,
              ),
            ),
          ),
        ),
      );
}

class _JebenaPainter extends CustomPainter {
  const _JebenaPainter({required this.phase});
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 160;
    canvas.scale(scale, scale);
    final body = Paint()..color = JebenaTheme.terracotta;
    final dark = Paint()..color = JebenaTheme.surface;
    final rim = Paint()
      ..color = JebenaTheme.saffron
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    final jug = Path()
      ..moveTo(60, 42)
      ..cubicTo(45, 58, 36, 73, 37, 94)
      ..cubicTo(38, 121, 55, 139, 80, 139)
      ..cubicTo(105, 139, 122, 121, 123, 94)
      ..cubicTo(124, 73, 115, 58, 100, 42)
      ..close();
    canvas.drawPath(jug, body);
    canvas.drawOval(const Rect.fromLTWH(56, 34, 48, 15), dark);
    canvas.drawOval(
        const Rect.fromLTWH(59, 32, 42, 8), rim..style = PaintingStyle.stroke);
    canvas.drawPath(
      Path()
        ..moveTo(114, 77)
        ..cubicTo(142, 67, 148, 77, 130, 90)
        ..lineTo(119, 96),
      rim..strokeWidth = 9,
    );
    canvas.drawArc(const Rect.fromLTWH(101, 65, 43, 38), -1.1, 1.6, false, rim);
    canvas.drawLine(
        const Offset(51, 87), const Offset(109, 87), rim..strokeWidth = 3);
    canvas.drawCircle(const Offset(67, 102), 3, dark);
    canvas.drawCircle(const Offset(93, 102), 3, dark);
    canvas.drawArc(
        const Rect.fromLTWH(68, 100, 24, 15),
        .1,
        math.pi - .2,
        false,
        Paint()
          ..color = dark.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3);
    final steam = Paint()
      ..color = JebenaTheme.cream.withValues(alpha: .7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final x = 65.0 + i * 15;
      final offset = phase * 20;
      canvas.drawPath(
        Path()
          ..moveTo(x, 25 + offset)
          ..cubicTo(x - 8, 18 + offset, x + 8, 11 + offset, x, 3 + offset),
        steam,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _JebenaPainter oldDelegate) =>
      oldDelegate.phase != phase;
}

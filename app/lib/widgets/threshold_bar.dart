import 'package:flutter/material.dart';

/// Thin progress bar with a tick at the 80% attendance requirement.
class ThresholdBar extends StatelessWidget {
  const ThresholdBar({
    super.key,
    required this.value,
    required this.color,
    required this.track,
    required this.tick,
    this.threshold = 0.8,
  });

  final double value;
  final Color color;
  final Color track;
  final Color tick;
  final double threshold;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        return SizedBox(
          height: 9,
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              Container(
                height: 3,
                decoration: BoxDecoration(color: track, borderRadius: BorderRadius.circular(2)),
              ),
              Container(
                height: 3,
                width: w * value.clamp(0.0, 1.0),
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
              ),
              Positioned(
                left: w * threshold - 0.75,
                child: Container(width: 1.5, height: 9, color: tick),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Thin ring showing a 0..1 ratio, with the label centred inside.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.value,
    required this.color,
    required this.track,
    required this.child,
    this.size = 112,
    this.stroke = 3,
  });

  final double value;
  final Color color;
  final Color track;
  final Widget child;
  final double size;
  final double stroke;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _RingPainter(value.clamp(0.0, 1.0), color, track, stroke),
        child: Center(child: child),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color, this.track, this.stroke);

  final double value;
  final Color color;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final arc = rect.deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arc, 0, 6.2832, false, paint..color = track);
    if (value > 0) {
      canvas.drawArc(arc, -1.5708, 6.2832 * value, false, paint..color = color);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color || old.track != track || old.stroke != stroke;
}

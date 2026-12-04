import 'package:flutter/material.dart';

import '../../../core/palette.dart';
import '../../../core/theme.dart';

/// Soft paint washes behind the auth screens.
class AuthBackdrop extends StatelessWidget {
  const AuthBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(painter: _PaintWashPainter(), size: Size.infinite),
      ),
    );
  }
}

class _PaintWashPainter extends CustomPainter {
  const _PaintWashPainter();

  @override
  void paint(Canvas canvas, Size size) {
    _wash(
      canvas,
      center: Offset(size.width * 0.98, size.height * 0.02),
      radius: size.width * 0.62,
      color: clay,
      opacity: 0.16,
    );
    _wash(
      canvas,
      center: Offset(size.width * -0.08, size.height * 0.44),
      radius: size.width * 0.46,
      color: sage,
      opacity: 0.13,
    );
    _wash(
      canvas,
      center: Offset(size.width * 0.88, size.height * 1.02),
      radius: size.width * 0.54,
      color: const Color(0xFFD3BA9A),
      opacity: 0.2,
    );
  }

  void _wash(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required Color color,
    required double opacity,
  }) {
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: opacity),
          color.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(covariant _PaintWashPainter oldDelegate) => false;
}

/// The clay dot + wordmark used across the app.
class WallhueMark extends StatelessWidget {
  const WallhueMark({super.key, this.fontSize = 20});

  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: fontSize * 0.62,
          height: fontSize * 0.62,
          decoration: const BoxDecoration(color: clay, shape: BoxShape.circle),
        ),
        SizedBox(width: fontSize * 0.45),
        Text(
          'Wallhue',
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
            color: ink,
            height: 1,
          ),
        ),
      ],
    );
  }
}

/// A quiet strip of the app's paint palette.
class PaletteStrip extends StatelessWidget {
  const PaletteStrip({super.key});

  static const _names = ['Sand', 'Clay', 'Blush', 'Sage', 'Teal'];

  @override
  Widget build(BuildContext context) {
    final colors = [
      for (final name in _names)
        wallPalette.firstWhere((entry) => entry.name == name),
    ];

    return Semantics(
      label: 'Wallhue paint palette',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final entry in colors)
            Padding(
              padding: const EdgeInsets.only(right: 5),
              child: Tooltip(
                message: entry.name,
                child: Container(
                  width: 20,
                  height: 9,
                  decoration: BoxDecoration(
                    color: entry.color,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: ink.withValues(alpha: 0.08),
                      width: 0.8,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

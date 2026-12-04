import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// On-device approximation of the backend render: recolors only the masked
/// pixels while keeping the photo's luminance (shadows, highlights, texture).
class WallPreviewPainter extends CustomPainter {
  WallPreviewPainter({
    required this.photo,
    required this.mask,
    required this.color,
    required this.strength,
  });

  final ui.Image photo;
  final ui.Image mask;
  final Color color;
  final double strength;

  /// Paints [color] with alpha from the mask's luminance.
  ///
  /// `ColorFilter.compose` is unavailable, so one matrix does both jobs.
  ColorFilter _maskColorFilter(Color color, double opacity) {
    final alpha = color.a * opacity;
    return ColorFilter.matrix(<double>[
      0,
      0,
      0,
      0,
      color.r * 255,
      0,
      0,
      0,
      0,
      color.g * 255,
      0,
      0,
      0,
      0,
      color.b * 255,
      0.2126 * alpha,
      0.7152 * alpha,
      0.0722 * alpha,
      0,
      0,
    ]);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final imageSize = Size(photo.width.toDouble(), photo.height.toDouble());
    final fitted = applyBoxFit(BoxFit.contain, imageSize, size);
    final dst = Alignment.center.inscribe(
      fitted.destination,
      Offset.zero & size,
    );
    final src = Offset.zero & imageSize;
    final imagePaint = Paint()..filterQuality = FilterQuality.medium;

    canvas.drawImageRect(photo, src, dst, imagePaint);

    final opacity = strength.clamp(0.0, 1.0);
    if (opacity < 0.01) return;

    // The mask is white-on-black: the matrix paints the wall color and takes
    // alpha from the mask's luminance, so black stays transparent.
    // BlendMode.color then keeps the photo's shadows and highlights.
    final maskSize = Size(mask.width.toDouble(), mask.height.toDouble());
    canvas.drawImageRect(
      mask,
      Offset.zero & maskSize,
      dst,
      Paint()
        ..blendMode = BlendMode.color
        ..filterQuality = FilterQuality.medium
        ..colorFilter = _maskColorFilter(color, opacity),
    );
  }

  @override
  bool shouldRepaint(covariant WallPreviewPainter oldDelegate) =>
      oldDelegate.photo != photo ||
      oldDelegate.mask != mask ||
      oldDelegate.color != color ||
      oldDelegate.strength != strength;
}

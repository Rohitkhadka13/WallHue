import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/mask_rendering.dart';
import '../../models/mask_stroke.dart';

/// Draws the photo, dims everything outside the painted mask, and tints the
/// selected wall so the mask reads clearly.
class MaskEditorPainter extends CustomPainter {
  MaskEditorPainter({
    required this.photo,
    required this.strokes,
    required this.accent,
  });

  final ui.Image photo;
  final List<MaskStroke> strokes;
  final Color accent;

  static const _dim = Color(0x99000000);

  @override
  void paint(Canvas canvas, Size size) {
    final imageSize = Size(photo.width.toDouble(), photo.height.toDouble());
    final fitted = applyBoxFit(BoxFit.contain, imageSize, size);
    final dst = Alignment.center.inscribe(
      fitted.destination,
      Offset.zero & size,
    );

    canvas.drawImageRect(
      photo,
      Offset.zero & imageSize,
      dst,
      Paint()..filterQuality = FilterQuality.medium,
    );

    // Dim everything the user has not painted.
    canvas.saveLayer(dst, Paint());
    canvas.drawRect(dst, Paint()..color = _dim);
    for (final stroke in strokes) {
      paintMaskStroke(
        canvas,
        stroke,
        dst,
        color: _dim,
        blendMode: stroke.eraser ? BlendMode.srcOver : BlendMode.clear,
      );
    }
    canvas.restore();

    // Tint the selected wall so the mask reads clearly.
    canvas.saveLayer(dst, Paint());
    for (final stroke in strokes) {
      paintMaskStroke(
        canvas,
        stroke,
        dst,
        color: accent.withValues(alpha: 0.32),
        blendMode: stroke.eraser ? BlendMode.clear : BlendMode.srcOver,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant MaskEditorPainter oldDelegate) =>
      oldDelegate.photo != photo ||
      oldDelegate.strokes != strokes ||
      oldDelegate.accent != accent;
}

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/mask_stroke.dart';

/// Paints one stroke inside [rect], scaling normalized coordinates to it.
void paintMaskStroke(
  Canvas canvas,
  MaskStroke stroke,
  Rect rect, {
  required Color color,
  required BlendMode blendMode,
}) {
  if (stroke.points.isEmpty) return;

  final points = [
    for (final point in stroke.points)
      Offset(
        rect.left + point.dx * rect.width,
        rect.top + point.dy * rect.height,
      ),
  ];
  final strokeWidth = (stroke.width * rect.width).clamp(1.0, rect.width);
  final paint = Paint()
    ..color = color
    ..blendMode = blendMode
    ..isAntiAlias = true;

  if (points.length == 1) {
    canvas.drawCircle(
      points.first,
      strokeWidth / 2,
      paint..style = PaintingStyle.fill,
    );
    return;
  }

  final path = Path()..moveTo(points.first.dx, points.first.dy);
  if (points.length == 2) {
    path.lineTo(points[1].dx, points[1].dy);
  } else {
    // Smooth the polyline with quadratic curves through midpoints.
    for (var i = 1; i < points.length - 1; i++) {
      final midpoint = Offset(
        (points[i].dx + points[i + 1].dx) / 2,
        (points[i].dy + points[i + 1].dy) / 2,
      );
      path.quadraticBezierTo(
        points[i].dx,
        points[i].dy,
        midpoint.dx,
        midpoint.dy,
      );
    }
    path.lineTo(points.last.dx, points.last.dy);
  }

  paint
    ..style = PaintingStyle.stroke
    ..strokeWidth = strokeWidth
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  canvas.drawPath(path, paint);
}

class MaskRenderResult {
  const MaskRenderResult({required this.image, required this.pngBytes});

  final ui.Image image;
  final Uint8List pngBytes;
}

/// Rasterizes the strokes as a white-on-black mask at the photo's full size.
Future<MaskRenderResult> renderMaskPng(
  ui.Image photo,
  List<MaskStroke> strokes,
) async {
  final width = photo.width;
  final height = photo.height;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final rect = Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());

  canvas.drawRect(rect, Paint()..color = const Color(0xFF000000));
  for (final stroke in strokes) {
    paintMaskStroke(
      canvas,
      stroke,
      rect,
      color: stroke.eraser ? const Color(0xFF000000) : const Color(0xFFFFFFFF),
      blendMode: BlendMode.srcOver,
    );
  }

  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(width, height);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) {
      throw StateError('Could not encode the mask image.');
    }
    return MaskRenderResult(
      image: image,
      pngBytes: data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
  } finally {
    picture.dispose();
  }
}

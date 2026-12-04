import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:ai_home_decor/core/mask_rendering.dart';
import 'package:ai_home_decor/features/studio/wall_preview_painter.dart';
import 'package:ai_home_decor/models/mask_stroke.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<ui.Image> _record(
  int width,
  int height,
  void Function(Canvas canvas, Size size) draw,
) async {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder), Size(width.toDouble(), height.toDouble()));
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  return image;
}

Future<Uint8List> _rgba(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

int _channel(Uint8List bytes, int width, int x, int y, int channel) =>
    bytes[(y * width + x) * 4 + channel];

void main() {
  test('mask export is white on black at the photo resolution', () async {
    final photo = await _record(
      100,
      100,
      (canvas, size) =>
          canvas.drawRect(Offset.zero & size, Paint()..color = Colors.grey),
    );
    final result = await renderMaskPng(photo, [
      MaskStroke(
        points: const [Offset(0.2, 0.5), Offset(0.8, 0.5)],
        width: 0.1,
        eraser: false,
      ),
    ]);

    expect(result.image.width, 100);
    expect(result.image.height, 100);

    final bytes = await _rgba(result.image);
    expect(_channel(bytes, 100, 50, 50, 0), 255);
    expect(_channel(bytes, 100, 50, 50, 3), 255);
    expect(_channel(bytes, 100, 5, 5, 0), 0);
    expect(_channel(bytes, 100, 5, 5, 3), 255);
  });

  test('eraser strokes punch holes in the mask', () async {
    final photo = await _record(
      100,
      100,
      (canvas, size) =>
          canvas.drawRect(Offset.zero & size, Paint()..color = Colors.grey),
    );
    final result = await renderMaskPng(photo, [
      MaskStroke(
        points: const [Offset(0.2, 0.5), Offset(0.8, 0.5)],
        width: 0.2,
        eraser: false,
      ),
      MaskStroke(
        points: const [Offset(0.2, 0.5), Offset(0.8, 0.5)],
        width: 0.1,
        eraser: true,
      ),
    ]);

    final bytes = await _rgba(result.image);
    expect(_channel(bytes, 100, 50, 50, 0), lessThan(10));
    expect(_channel(bytes, 100, 50, 42, 0), greaterThan(200));
  });

  test('preview recolors masked pixels only and keeps the lighting', () async {
    final photo = await _record(100, 100, (canvas, size) {
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 50, 100),
        Paint()..color = const Color(0xFFC8C8C8),
      );
      canvas.drawRect(
        const Rect.fromLTWH(50, 0, 50, 100),
        Paint()..color = const Color(0xFF78503C),
      );
    });
    final mask = await _record(100, 100, (canvas, size) {
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 50, 100),
        Paint()..color = Colors.white,
      );
      canvas.drawRect(
        const Rect.fromLTWH(50, 0, 50, 100),
        Paint()..color = Colors.black,
      );
    });

    final painter = WallPreviewPainter(
      photo: photo,
      mask: mask,
      color: const Color(0xFFC96F4A),
      strength: 1.0,
    );
    final rendered = await _record(100, 100, painter.paint);
    final bytes = await _rgba(rendered);

    final red = _channel(bytes, 100, 20, 50, 0);
    final green = _channel(bytes, 100, 20, 50, 1);
    final blue = _channel(bytes, 100, 20, 50, 2);
    expect(red, greaterThan(green));
    expect(green, greaterThan(blue));
    expect(red, greaterThan(150), reason: 'light gray stays light');

    expect(_channel(bytes, 100, 80, 50, 0), 120);
    expect(_channel(bytes, 100, 80, 50, 1), 80);
    expect(_channel(bytes, 100, 80, 50, 2), 60);
  });
}

import 'dart:ui';

/// A brush or eraser stroke in normalized image coordinates.
///
/// [points] are fractions of the image width/height (0..1); [width] is a
/// fraction of the image width.
class MaskStroke {
  const MaskStroke({
    required this.points,
    required this.width,
    required this.eraser,
  });

  final List<Offset> points;
  final double width;
  final bool eraser;

  MaskStroke addPoint(Offset point) {
    return MaskStroke(points: [...points, point], width: width, eraser: eraser);
  }

  Offset get lastPoint => points.last;
}

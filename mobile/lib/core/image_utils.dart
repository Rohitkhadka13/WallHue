import 'dart:typed_data';
import 'dart:ui' as ui;

/// Decodes encoded image bytes (JPEG/PNG) into a GPU image usable by painters.
Future<ui.Image> decodeUiImage(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    final frame = await codec.getNextFrame();
    return frame.image;
  } finally {
    codec.dispose();
  }
}

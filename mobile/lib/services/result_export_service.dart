import 'dart:io';
import 'dart:typed_data';

import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// A user-facing save/share failure.
class ExportException implements Exception {
  const ExportException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Platform boundary for the result screen.
abstract class ResultExportService {
  Future<void> saveToGallery(Uint8List bytes);

  Future<void> share(Uint8List bytes);
}

class PlatformResultExportService implements ResultExportService {
  const PlatformResultExportService();

  @override
  Future<void> saveToGallery(Uint8List bytes) async {
    final granted =
        await Gal.hasAccess(toAlbum: true) ||
        await Gal.requestAccess(toAlbum: true);
    if (!granted) {
      throw const ExportException('Allow photo access to save this image.');
    }

    try {
      await Gal.putImageBytes(
        bytes,
        album: 'Wallhue',
        name: 'wallhue_${DateTime.now().millisecondsSinceEpoch}',
      );
    } on GalException catch (error) {
      throw ExportException(
        error.type == GalExceptionType.accessDenied
            ? 'Allow photo access to save this image.'
            : 'Could not save the image.',
      );
    }
  }

  @override
  Future<void> share(Uint8List bytes) async {
    final directory = await getTemporaryDirectory();
    final file = File(
      '${directory.path}/wallhue_${DateTime.now().millisecondsSinceEpoch}.jpg',
    );
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'image/jpeg')],
        text: 'My room, repainted with Wallhue.',
      ),
    );
  }
}

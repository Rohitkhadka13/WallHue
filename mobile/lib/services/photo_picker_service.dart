import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

import '../models/photo_source.dart';

/// A photo selected from the gallery or camera, ready to upload.
class PickedPhoto {
  const PickedPhoto({required this.bytes, required this.filename});

  final Uint8List bytes;
  final String filename;
}

/// Platform boundary for picking a room photo.
abstract class PhotoPickerService {
  Future<PickedPhoto?> pick(RoomPhotoSource source);
}

class PlatformPhotoPickerService implements PhotoPickerService {
  const PlatformPhotoPickerService();

  @override
  Future<PickedPhoto?> pick(RoomPhotoSource source) async {
    final file = await ImagePicker().pickImage(
      source: switch (source) {
        RoomPhotoSource.gallery => ImageSource.gallery,
        RoomPhotoSource.camera => ImageSource.camera,
      },
      maxWidth: 2048,
      maxHeight: 2048,
      imageQuality: 90,
    );
    if (file == null) return null;

    return PickedPhoto(bytes: await file.readAsBytes(), filename: file.name);
  }
}

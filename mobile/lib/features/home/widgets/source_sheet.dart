import 'package:flutter/material.dart';

import '../../../models/photo_source.dart';

/// Asks whether the next room photo comes from the gallery or the camera.
Future<RoomPhotoSource?> showRoomSourceSheet(BuildContext context) {
  return showModalBottomSheet<RoomPhotoSource>(
    context: context,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 10),
              child: Text(
                'Add a room',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              subtitle: const Text('Use a photo you already have'),
              onTap: () => Navigator.pop(context, RoomPhotoSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              subtitle: const Text('Shoot the wall straight on'),
              onTap: () => Navigator.pop(context, RoomPhotoSource.camera),
            ),
          ],
        ),
      ),
    ),
  );
}

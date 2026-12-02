import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

/// Photo from the camera or the gallery, already reduced (the API accepts up to 5 MB; a phone photo can weigh more).
/// Android 7-15: image_picker uses the system camera and photo picker, so the app asks for no storage permission.
class MediaPicker {
  MediaPicker([ImagePicker? picker]) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  static const maxSide = 1600.0;
  static const quality = 82;

  /// Asks "Cámara o Galería" and returns the path of the reduced image, or null if cancelled.
  Future<String?> pick(BuildContext context) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Tomar una foto'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Elegir de la galería'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return null;
    final file = await _picker.pickImage(source: source, maxWidth: maxSide, maxHeight: maxSide, imageQuality: quality);
    return file?.path;
  }
}

final mediaPickerProvider = Provider<MediaPicker>((ref) => MediaPicker());

import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';

class PickedImageData {
  final Uint8List bytes;
  final String name;
  final int sizeInBytes;

  const PickedImageData({
    required this.bytes,
    required this.name,
    required this.sizeInBytes,
  });

  String get formattedSize {
    if (sizeInBytes < 1024) return '$sizeInBytes B';
    if (sizeInBytes < 1024 * 1024) {
      return '${(sizeInBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(sizeInBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class ImageService {
  final ImagePicker _picker = ImagePicker();

  /// Pick an image file from the device storage / gallery / file upload
  Future<PickedImageData?> pickImageFromGallery() async {
    try {
      final XFile? file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 92,
      );
      if (file == null) return null;

      final bytes = await file.readAsBytes();
      return PickedImageData(
        bytes: bytes,
        name: file.name.isNotEmpty ? file.name : 'uploaded_fruit.jpg',
        sizeInBytes: bytes.length,
      );
    } catch (e) {
      return null;
    }
  }

  /// Capture a new live image using the device camera
  Future<PickedImageData?> captureImageFromCamera() async {
    try {
      final XFile? file = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 92,
      );
      if (file == null) return null;

      final bytes = await file.readAsBytes();
      return PickedImageData(
        bytes: bytes,
        name: file.name.isNotEmpty ? file.name : 'camera_fruit.jpg',
        sizeInBytes: bytes.length,
      );
    } catch (e) {
      return null;
    }
  }
}

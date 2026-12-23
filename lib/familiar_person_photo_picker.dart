import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;

class FamiliarPersonPhoto {
  final String name;
  final Uint8List bytes;

  const FamiliarPersonPhoto({required this.name, required this.bytes});
}

class PhotoSelectionException implements Exception {
  final String message;

  const PhotoSelectionException(this.message);

  @override
  String toString() => message;
}

class FamiliarPersonPhotoPicker {
  static const int minPhotos = 1;
  static const int maxPhotos = 3;

  static const int maxPhotoBytes = 5 * 1024 * 1024;
  static const int maxTotalBytes = maxPhotos * maxPhotoBytes;

  static const int maxImageDimension = 6000;
  static const int maxImagePixels = 24000000;

  static final ImagePicker _picker = ImagePicker();

  static bool _isPicking = false;

  static bool get isPicking => _isPicking;

  static String? validatePhotoCount(int count) {
    if (count < minPhotos) {
      return 'Please select at least one photo.';
    }

    if (count > maxPhotos) {
      return 'You can select a maximum of three photos.';
    }

    return null;
  }

  static Future<void> _validateImage(Uint8List bytes) async {
    ui.Codec? codec;
    ui.Image? decodedImage;

    try {
      final decoder = img.findDecoderForData(bytes);

      if (decoder == null ||
          (decoder is! img.JpegDecoder &&
              decoder is! img.PngDecoder &&
              decoder is! img.WebPDecoder)) {
        throw const PhotoSelectionException(
          'Please select a JPG, PNG, or WebP image.',
        );
      }

      final info = decoder.startDecode(bytes);

      if (info == null) {
        throw const PhotoSelectionException(
          'Unable to read image information.',
        );
      }

      final width = info.width;
      final height = info.height;

      if (width <= 0 || height <= 0) {
        throw const PhotoSelectionException('Invalid image dimensions.');
      }

      if (width > maxImageDimension ||
          height > maxImageDimension ||
          width * height > maxImagePixels) {
        throw const PhotoSelectionException('Image resolution is too large.');
      }

      if (decoder.numFrames() != 1) {
        throw const PhotoSelectionException(
          'Please select a non-animated image.',
        );
      }

      codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: width > 256 ? 256 : width,
        allowUpscaling: false,
      );

      if (codec.frameCount != 1) {
        throw const PhotoSelectionException(
          'Please select a non-animated image.',
        );
      }

      final frame = await codec.getNextFrame();
      decodedImage = frame.image;
    } on PhotoSelectionException {
      rethrow;
    } catch (error, stackTrace) {
      if (kDebugMode) {
        debugPrint('IMAGE VALIDATION ERROR: $error');
        debugPrintStack(stackTrace: stackTrace);
      }

      throw const PhotoSelectionException(
        'The selected file is not a valid supported image.',
      );
    } finally {
      decodedImage?.dispose();
      codec?.dispose();
    }
  }

  static Future<FamiliarPersonPhoto?> pickSinglePhoto() async {
    final photos = await _pickAvailablePhotos(1);

    return photos.isEmpty ? null : photos.single;
  }

  static Future<List<FamiliarPersonPhoto>> pickPhotos({
    required int currentCount,
  }) async {
    if (currentCount < 0 || currentCount > maxPhotos) {
      throw ArgumentError('Invalid photo count.');
    }

    return _pickAvailablePhotos(maxPhotos - currentCount);
  }

  static Future<List<FamiliarPersonPhoto>> _pickAvailablePhotos(
    int remainingSlots,
  ) async {
    if (_isPicking) {
      throw const PhotoSelectionException(
        'Photo selection is already in progress.',
      );
    }

    if (remainingSlots == 0) {
      return [];
    }

    _isPicking = true;

    try {
      final List<XFile> selectedImages;

      if (remainingSlots == 1) {
        final image = await _picker.pickImage(source: ImageSource.gallery);

        selectedImages = image == null ? [] : [image];
      } else {
        selectedImages = await _picker.pickMultiImage(limit: remainingSlots);
      }

      if (selectedImages.length > remainingSlots) {
        throw PhotoSelectionException(
          'You can select a maximum of $remainingSlots more photos.',
        );
      }

      final photos = <FamiliarPersonPhoto>[];
      int totalBytes = 0;

      for (final image in selectedImages) {
        final fileSize = await image.length();

        if (fileSize <= 0) {
          throw const PhotoSelectionException('The selected photo is empty.');
        }

        if (fileSize > maxPhotoBytes) {
          throw const PhotoSelectionException(
            'Each photo must be 5 MB or smaller.',
          );
        }

        final bytes = await image.readAsBytes();

        if (bytes.isEmpty) {
          throw const PhotoSelectionException(
            'Unable to read the selected photo.',
          );
        }

        if (bytes.length > maxPhotoBytes) {
          throw const PhotoSelectionException(
            'Each photo must be 5 MB or smaller.',
          );
        }

        totalBytes += bytes.length;

        if (totalBytes > maxTotalBytes) {
          throw const PhotoSelectionException(
            'The total photo size exceeds 15 MB.',
          );
        }

        await _validateImage(bytes);

        photos.add(FamiliarPersonPhoto(name: image.name, bytes: bytes));
      }

      return photos;
    } finally {
      _isPicking = false;
    }
  }
}

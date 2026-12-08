import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path/path.dart' as p;

import '../../../core/exceptions/app_exception.dart';
import '../../../domain/entities/presentation.dart';
import 'wifi_slide_image.dart';

const _importConcurrency = 3;

class ImageSlideImporter {
  Future<List<Slide>> import(
    List<String> paths,
    Directory directory,
    void Function(ImportProgress) progress,
    void Function() check,
  ) async {
    if (paths.any(
      (path) =>
          !['.png', '.jpg', '.jpeg'].contains(p.extension(path).toLowerCase()),
    )) {
      throw const AppException(
        'Use um único PPTX ou PDF, ou uma sequência de imagens PNG/JPG.',
      );
    }
    check();
    progress(ImportProgress(0, paths.length));
    final slides = List<Slide?>.filled(paths.length, null);
    var nextIndex = 0;
    var completed = 0;
    ({Object error, StackTrace stack})? failure;

    Future<void> worker() async {
      while (failure == null) {
        try {
          check();
        } catch (error, stack) {
          failure ??= (error: error, stack: stack);
          return;
        }
        final index = nextIndex;
        if (index >= paths.length) return;
        nextIndex++;
        try {
          final path = paths[index];
          final bytes = await File(path).readAsBytes();
          if (failure != null) return;
          check();
          final slide = await _openImage(bytes, path, directory, index);
          if (failure != null) return;
          check();
          slides[index] = slide;
          completed++;
          progress(ImportProgress(completed, paths.length));
        } catch (error, stack) {
          failure ??= (error: error, stack: stack);
          return;
        }
      }
    }

    final workerCount = min(_importConcurrency, paths.length);
    await Future.wait([for (var i = 0; i < workerCount; i++) worker()]);
    if (failure != null) {
      Error.throwWithStackTrace(failure!.error, failure!.stack);
    }
    check();
    return slides.cast<Slide>();
  }

  Future<Slide> _openImage(
    Uint8List bytes,
    String path,
    Directory directory,
    int index,
  ) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = await ui.ImageDescriptor.encoded(buffer)
        .whenComplete(buffer.dispose);
    try {
      final maxDim = max(descriptor.width, descriptor.height);
      if (maxDim <= 0) {
        throw const AppException('Falha ao preparar a imagem do slide.');
      }
      final factor = min(1.0, 1920 / maxDim);
      final title = p.basenameWithoutExtension(path);
      final png = _isPngHeader(bytes);
      final jpeg = _isJpegHeader(bytes);

      // Fast path: keep original PNG/JPEG bytes without decoding pixels when
      // already within 1920px and guaranteed single-frame with standard orientation.
      if (factor == 1 &&
          ((png && !_isAnimatedPng(bytes)) ||
              (jpeg && !_hasExifSegment(bytes)))) {
        final name =
            'slide_${index.toString().padLeft(4, '0')}.${png ? 'png' : 'jpg'}';
        final file = await File(
          p.join(directory.path, name),
        ).writeAsBytes(bytes);
        return Slide(
          fileName: name,
          path: file.path,
          width: descriptor.width,
          height: descriptor.height,
          title: title,
        );
      }

      final codec = await descriptor.instantiateCodec(
        targetWidth: max(1, (descriptor.width * factor).round()),
        targetHeight: max(1, (descriptor.height * factor).round()),
      );
      try {
        final image = (await codec.getNextFrame()).image;
        try {
          if (factor == 1 && codec.frameCount == 1 && (png || jpeg)) {
            // Keep the original encoding and an immutable copy for LAN readers.
            final name =
                'slide_${index.toString().padLeft(4, '0')}.${png ? 'png' : 'jpg'}';
            final file = await File(
              p.join(directory.path, name),
            ).writeAsBytes(bytes);
            return Slide(
              fileName: name,
              path: file.path,
              width: image.width,
              height: image.height,
              title: title,
            );
          }
          if (jpeg && factor < 1) {
            final encoded = await encodeOpaqueJpegFromImage(image);
            if (encoded != null) {
              final name = 'slide_${index.toString().padLeft(4, '0')}.jpg';
              final file = await File(
                p.join(directory.path, name),
              ).writeAsBytes(encoded);
              return Slide(
                fileName: name,
                path: file.path,
                width: image.width,
                height: image.height,
                title: title,
              );
            }
          }
          return await saveImage(image, directory, index, title);
        } finally {
          image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  }

  Future<Slide> saveImageBytes(
    Uint8List bytes,
    Directory directory, {
    required String fileName,
    String title = 'Recorte colado',
  }) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = await ui.ImageDescriptor.encoded(buffer)
        .whenComplete(buffer.dispose);
    try {
      final maxDim = max(descriptor.width, descriptor.height);
      if (maxDim <= 0) {
        throw const AppException('Falha ao preparar a imagem do slide.');
      }
      final factor = min(1.0, 1920 / maxDim);
      final codec = await descriptor.instantiateCodec(
        targetWidth: max(1, (descriptor.width * factor).round()),
        targetHeight: max(1, (descriptor.height * factor).round()),
      );
      try {
        final image = (await codec.getNextFrame()).image;
        try {
          return await _saveImageAs(image, directory, fileName, title);
        } finally {
          image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  }

  Future<Slide> createBlankSlide(
    Directory directory, {
    required String fileName,
    String title = 'Slide em branco',
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src);
    final picture = recorder.endRecording();
    ui.Image? image;
    try {
      image = await picture.toImage(1920, 1080);
      return await _saveImageAs(image, directory, fileName, title);
    } finally {
      image?.dispose();
      picture.dispose();
    }
  }

  Future<Slide> saveImage(
    ui.Image image,
    Directory dir,
    int index,
    String title,
  ) => _saveImageAs(
    image,
    dir,
    'slide_${index.toString().padLeft(4, '0')}.png',
    title,
  );

  Future<Slide> _saveImageAs(
    ui.Image image,
    Directory dir,
    String fileName,
    String title,
  ) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) {
      throw const AppException('Falha ao preparar a imagem do slide.');
    }
    final file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    return Slide(
      fileName: fileName,
      path: file.path,
      width: image.width,
      height: image.height,
      title: title,
    );
  }
}

bool _isPngHeader(Uint8List bytes) =>
    bytes.length >= 8 &&
    bytes[0] == 0x89 &&
    bytes[1] == 0x50 &&
    bytes[2] == 0x4e &&
    bytes[3] == 0x47;

bool _isJpegHeader(Uint8List bytes) =>
    bytes.length >= 3 &&
    bytes[0] == 0xff &&
    bytes[1] == 0xd8 &&
    bytes[2] == 0xff;

/// Returns true if the PNG declares an APNG animation control chunk (`acTL`)
/// before `IDAT`, or if chunk framing looks malformed (fail-safe to codec).
bool _isAnimatedPng(Uint8List bytes) {
  var offset = 8;
  while (offset + 12 <= bytes.length) {
    final length =
        (bytes[offset] << 24) |
        (bytes[offset + 1] << 16) |
        (bytes[offset + 2] << 8) |
        bytes[offset + 3];
    final t0 = bytes[offset + 4];
    final t1 = bytes[offset + 5];
    final t2 = bytes[offset + 6];
    final t3 = bytes[offset + 7];
    // 'acTL'
    if (t0 == 0x61 && t1 == 0x63 && t2 == 0x54 && t3 == 0x4c) return true;
    // 'IDAT' or 'IEND'
    if ((t0 == 0x49 && t1 == 0x44 && t2 == 0x41 && t3 == 0x54) ||
        (t0 == 0x49 && t1 == 0x45 && t2 == 0x4e && t3 == 0x44)) {
      return false;
    }
    final next = offset + 12 + length;
    if (length < 0 || next > bytes.length) return true;
    offset = next;
  }
  return true;
}

/// Returns true if the JPEG contains an APP1 EXIF segment (which may carry an
/// orientation tag requiring decoded dimensions) or malformed markers.
bool _hasExifSegment(Uint8List bytes) {
  var offset = 2;
  while (offset + 2 <= bytes.length) {
    while (offset < bytes.length && bytes[offset] == 0xff) {
      offset++;
    }
    if (offset >= bytes.length) return true;
    final marker = bytes[offset++];
    // Start of Scan (0xDA) or End of Image (0xD9): metadata finished.
    if (marker == 0xda || marker == 0xd9) return false;
    // Standalone markers without length field (RST0..RST7, TEM).
    if (marker == 0x01 || (marker >= 0xd0 && marker <= 0xd7)) continue;
    if (offset + 2 > bytes.length) return true;
    final length = (bytes[offset] << 8) | bytes[offset + 1];
    if (length < 2 || offset + length > bytes.length) return true;
    if (marker == 0xe1 &&
        length >= 8 &&
        bytes[offset + 2] == 0x45 && // E
        bytes[offset + 3] == 0x78 && // x
        bytes[offset + 4] == 0x69 && // i
        bytes[offset + 5] == 0x66 && // f
        bytes[offset + 6] == 0x00 &&
        bytes[offset + 7] == 0x00) {
      return true;
    }
    offset += length;
  }
  return true;
}

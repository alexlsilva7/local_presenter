import 'dart:io';
import 'dart:ui' as ui;

import 'package:path/path.dart' as p;

import '../../../domain/entities/presentation.dart';
import '../../../domain/entities/slide_annotation.dart';
import '../../widgets/slide_annotation_overlay.dart';
import '../../widgets/whiteboard.dart';

Future<void> exportLessonPage(
  Directory directory, {
  required String name,
  required SlideFrame? frame,
  required WhiteboardBackground? background,
  required WhiteboardImagePlacement placement,
  required List<SlideAnnotation> marks,
}) async {
  ui.Image? source;
  if (frame != null) {
    final preparation = frame.preparation;
    preparation?.prioritize();
    if (preparation != null && !await preparation.ready) {
      throw FileSystemException('A página não pôde ser preparada.', frame.path);
    }
    final codec = await ui.instantiateImageCodec(
      await File(frame.path).readAsBytes(),
    );
    try {
      source = (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }
  try {
    final size = background == null && source != null
        ? ui.Size(source.width.toDouble(), source.height.toDouble())
        : const ui.Size(1920, 1080);
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    if (background != null) {
      canvas.drawColor(
        WhiteboardBackgroundPainter.fillColor(background),
        ui.BlendMode.src,
      );
      WhiteboardBackgroundPainter(background).paint(canvas, size);
    }
    if (source != null) {
      final sourceSize = ui.Size(
        source.width.toDouble(),
        source.height.toDouble(),
      );
      final destination = background == null
          ? ui.Offset.zero & size
          : whiteboardImageRect(size, placement, imageSize: sourceSize);
      canvas.drawImageRect(
        source,
        ui.Offset.zero & sourceSize,
        destination,
        ui.Paint()..filterQuality = ui.FilterQuality.medium,
      );
    }
    SlideAnnotationPainter(size, marks).paint(canvas, size);
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(
        size.width.round(),
        size.height.round(),
      );
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) throw StateError('A imagem da página está vazia.');
        await File(p.join(directory.path, '$name.png')).writeAsBytes(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  } finally {
    source?.dispose();
  }
}

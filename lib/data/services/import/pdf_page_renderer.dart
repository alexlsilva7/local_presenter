import 'dart:collection';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img show ChannelOrder;
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../../../core/exceptions/app_exception.dart';
import '../../../domain/entities/presentation.dart';
import 'wifi_slide_image.dart';

Slide pdfSlide(
  PdfPage page,
  Directory directory,
  int index, {
  PagePreparation? preparation,
}) {
  final scale = 1920 / max(page.width, page.height);
  final name = 'slide_${index.toString().padLeft(4, '0')}.png';
  return Slide(
    title: 'Slide ${index + 1}',
    width: max(1, (page.width * scale).round()),
    height: max(1, (page.height * scale).round()),
    fileName: name,
    path: p.join(directory.path, name),
    preparation: preparation,
  );
}

Future<void> renderPdfPage(
  PdfPage page,
  Slide target, {
  WifiVariantScheduler? wifiVariants,
}) async {
  final rendered = await page.render(
    width: target.width,
    height: target.height,
    fullWidth: target.width.toDouble(),
    fullHeight: target.height.toDouble(),
  );
  if (rendered == null) {
    throw const AppException('Não foi possível preparar a página do PDF.');
  }
  await _encodeRenderedPage(rendered, target, wifiVariants: wifiVariants);
}

Future<void> _encodeRenderedPage(
  PdfImage rendered,
  Slide target, {
  WifiVariantScheduler? wifiVariants,
}) async {
  Uint8List? bgraPixels;
  final pixelWidth = rendered.width;
  final pixelHeight = rendered.height;
  late final File pngFile;
  var pngLength = 0;
  try {
    final image = await rendered.createImage();
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) {
        throw const AppException(
          'Não foi possível preparar a imagem do slide.',
        );
      }
      pngLength = data.lengthInBytes;
      pngFile = await File(target.path).writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      if (pngLength >= wifiImageThreshold) {
        // Copy raw BGRA pixels before native PdfImage disposal to avoid GPU readback.
        bgraPixels = Uint8List.fromList(rendered.pixels);
      }
    } finally {
      image.dispose();
    }
  } finally {
    rendered.dispose();
  }
  if (bgraPixels != null) {
    if (wifiVariants != null) {
      wifiVariants.schedule(
        bgraPixels,
        width: pixelWidth,
        height: pixelHeight,
        order: img.ChannelOrder.bgra,
        png: pngFile,
        pngLength: pngLength,
      );
    } else {
      await writeWifiSlideVariantFromPixels(
        bgraPixels,
        width: pixelWidth,
        height: pixelHeight,
        order: img.ChannelOrder.bgra,
        png: pngFile,
        pngLength: pngLength,
      );
    }
  }
}

/// One renderer owns the document and overlaps PDFium rendering with PNG encoding.
class PdfPageRenderer {
  PdfPageRenderer(
    this.document,
    Directory directory, {
    this.sourcePath,
    this.retryPage,
  }) {
    slides = List.generate(document.pages.length, (index) {
      _pending.add(index);
      final preparation = PagePreparation(() {
        _priority
          ..clear()
          ..addAll([index, index + 1, index - 1].where(_pending.contains));
      });
      return pdfSlide(
        document.pages[index],
        directory,
        index,
        preparation: preparation,
      );
    });
  }
  final PdfDocument document;
  final String? sourcePath;
  final Future<bool> Function(int index, Slide slide)? retryPage;
  late final List<Slide> slides;
  final _pending = <int>{};
  final _priority = Queue<int>();
  final _wifiVariants = WifiVariantScheduler();
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() {
    _cancelled = true;
    _wifiVariants.cancel();
  }

  Future<bool> _retryRender(int index, Slide slide) async {
    if (retryPage != null) {
      try {
        return await retryPage!(index, slide);
      } catch (_) {
        return false;
      }
    }
    final path = sourcePath;
    if (path == null) return false;
    PdfDocument? doc;
    try {
      doc = await PdfDocument.openFile(path);
      if (index < 0 || index >= doc.pages.length) return false;
      await renderPdfPage(doc.pages[index], slide);
      return true;
    } catch (_) {
      return false;
    } finally {
      await doc?.dispose();
    }
  }

  Future<void> run() async {
    Future<void>? inFlightEncode;
    void markFailed(int index, Slide slide) {
      if (!_cancelled && (retryPage != null || sourcePath != null)) {
        slide.preparation!.setRetryHandler(() => _retryRender(index, slide));
      }
      slide.preparation!.finish(false);
    }

    try {
      while (_pending.isNotEmpty && !_cancelled) {
        final index = _priority.isEmpty
            ? _pending.first
            : _priority.removeFirst();
        _pending.remove(index);
        final slide = slides[index];
        PdfImage? rendered;
        try {
          rendered = await document.pages[index].render(
            width: slide.width,
            height: slide.height,
            fullWidth: slide.width.toDouble(),
            fullHeight: slide.height.toDouble(),
          );
          if (rendered == null) {
            throw const AppException(
              'Não foi possível preparar a página do PDF.',
            );
          }
        } catch (_) {
          rendered?.dispose();
          markFailed(index, slide);
          continue;
        }
        if (_cancelled) {
          rendered.dispose();
          break;
        }
        // Bound memory to at most two frames in flight: finish the previous
        // PNG encode before starting the next while PDFium renders ahead.
        if (inFlightEncode != null) {
          await inFlightEncode;
          inFlightEncode = null;
        }
        if (_cancelled) {
          rendered.dispose();
          break;
        }
        final pageImage = rendered;
        inFlightEncode = () async {
          try {
            await _encodeRenderedPage(
              pageImage,
              slide,
              wifiVariants: _wifiVariants,
            );
            slide.preparation!.finish(!_cancelled);
          } catch (_) {
            markFailed(index, slide);
          }
        }();
      }
      if (inFlightEncode != null) {
        await inFlightEncode;
        inFlightEncode = null;
      }
    } finally {
      if (inFlightEncode != null) {
        await inFlightEncode;
      }
      for (final slide in slides) {
        final preparation = slide.preparation!;
        preparation.clearPriority();
        if (preparation.result == null) preparation.finish(false);
      }
      _priority.clear();
      _pending.clear();
      await document.dispose();
      if (_cancelled) _wifiVariants.cancel();
      await _wifiVariants.drain();
    }
  }
}

import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;

const wifiImageThreshold = 450 * 1024;

File wifiSlideVariant(String path) => File('$path.wifi.jpg');

Future<void> writeWifiSlideVariant(
  ui.Image image,
  File png,
  int pngLength,
) async {
  if (pngLength < wifiImageThreshold) return;
  try {
    final data = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    if (data == null) return;
    final pixels = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    await writeWifiSlideVariantFromPixels(
      pixels,
      width: image.width,
      height: image.height,
      order: img.ChannelOrder.rgba,
      png: png,
      pngLength: pngLength,
    );
  } on Exception {
    // The original PNG remains usable.
  }
}

Future<bool> writeWifiSlideVariantFromPixels(
  Uint8List pixels, {
  required int width,
  required int height,
  required img.ChannelOrder order,
  required File png,
  required int pngLength,
}) async {
  if (pngLength < wifiImageThreshold) return false;
  final variant = wifiSlideVariant(png.path);
  if (await variant.exists()) return true;
  try {
    final jpeg = await Isolate.run(
      () => _opaqueJpeg(pixels, width, height, order),
    );
    if (jpeg != null && jpeg.length * 10 <= pngLength * 7) {
      return await _writeAtomic(variant, jpeg);
    }
    return false;
  } on Exception {
    return false;
  }
}

Future<File?> ensureWifiSlideVariantFromPngFile(File png, int pngLength) async {
  if (pngLength < wifiImageThreshold) return null;
  final variant = wifiSlideVariant(png.path);
  final existing = await variant.stat();
  if (existing.type == FileSystemEntityType.file && existing.size > 0) {
    return variant;
  }
  try {
    final pngPath = png.path;
    final jpeg = await Isolate.run(
      () => _opaqueJpegFromPngFile(pngPath, pngLength),
    );
    if (jpeg == null) return null;
    final written = await _writeAtomic(variant, jpeg);
    return written ? variant : null;
  } on Exception {
    return null;
  }
}

Future<Uint8List?> encodeOpaqueJpegFromImage(
  ui.Image image, {
  int quality = 90,
}) async {
  final data = await image.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  );
  if (data == null) return null;
  final width = image.width, height = image.height;
  final pixels = data.buffer.asUint8List(
    data.offsetInBytes,
    data.lengthInBytes,
  );
  return Isolate.run(
    () => _encodeJpegPixels(pixels, width, height, img.ChannelOrder.rgba, quality),
  );
}

/// Schedules `.wifi.jpg` generation off the critical rendering path with bounded
/// isolate concurrency and clean cancellation/drain support.
class WifiVariantScheduler {
  WifiVariantScheduler({this.concurrency = 2});

  final int concurrency;
  final _queue = Queue<_WifiJob>();
  int _active = 0;
  bool _cancelled = false;
  Completer<void>? _idle;

  void schedule(
    Uint8List pixels, {
    required int width,
    required int height,
    required img.ChannelOrder order,
    required File png,
    required int pngLength,
  }) {
    if (_cancelled || pngLength < wifiImageThreshold) return;
    _queue.add((
      pixels: pixels,
      width: width,
      height: height,
      order: order,
      png: png,
      pngLength: pngLength,
    ));
    _pump();
  }

  void cancel() {
    _cancelled = true;
    _queue.clear();
    _maybeCompleteIdle();
  }

  Future<void> drain() {
    if (_active == 0 && _queue.isEmpty) return Future.value();
    return (_idle ??= Completer<void>()).future;
  }

  void _pump() {
    while (!_cancelled && _active < concurrency && _queue.isNotEmpty) {
      final job = _queue.removeFirst();
      _active++;
      unawaited(_run(job));
    }
    _maybeCompleteIdle();
  }

  Future<void> _run(_WifiJob job) async {
    try {
      if (!_cancelled) {
        await writeWifiSlideVariantFromPixels(
          job.pixels,
          width: job.width,
          height: job.height,
          order: job.order,
          png: job.png,
          pngLength: job.pngLength,
        );
      }
    } finally {
      _active--;
      _pump();
    }
  }

  void _maybeCompleteIdle() {
    if (_active == 0 && _queue.isEmpty) {
      final completer = _idle;
      _idle = null;
      if (completer != null && !completer.isCompleted) completer.complete();
    }
  }
}

typedef _WifiJob = ({
  Uint8List pixels,
  int width,
  int height,
  img.ChannelOrder order,
  File png,
  int pngLength,
});

Future<bool> _writeAtomic(File target, Uint8List bytes) async {
  if (await target.exists()) return true;
  final tmp = File(
    '${target.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
  );
  try {
    await tmp.writeAsBytes(bytes);
    if (await target.exists()) {
      await _deleteQuietly(tmp);
      return true;
    }
    try {
      await tmp.rename(target.path);
      return true;
    } on FileSystemException {
      await _deleteQuietly(tmp);
      return await target.exists();
    }
  } on Exception {
    await _deleteQuietly(tmp);
    return false;
  }
}

Future<void> _deleteQuietly(File file) async {
  try {
    if (await file.exists()) await file.delete();
  } on FileSystemException {
    // Best-effort temp cleanup.
  }
}

Uint8List? _opaqueJpeg(
  Uint8List pixels,
  int width,
  int height,
  img.ChannelOrder order,
) {
  for (var offset = 3; offset < pixels.length; offset += 4) {
    if (pixels[offset] != 255) return null;
  }
  return _encodeJpegPixels(pixels, width, height, order, 88);
}

Uint8List _encodeJpegPixels(
  Uint8List pixels,
  int width,
  int height,
  img.ChannelOrder order,
  int quality,
) => img.encodeJpg(
  img.Image.fromBytes(
    width: width,
    height: height,
    bytes: pixels.buffer,
    bytesOffset: pixels.offsetInBytes,
    order: order,
  ),
  quality: quality,
  chroma: img.JpegChroma.yuv444,
);

Uint8List? _opaqueJpegFromPngFile(String pngPath, int pngLength) {
  final bytes = File(pngPath).readAsBytesSync();
  final decoded = img.decodePng(bytes);
  if (decoded == null) return null;
  if (decoded.hasAlpha) {
    final maxAlpha = decoded.maxChannelValue;
    for (final pixel in decoded) {
      if (pixel.a != maxAlpha) return null;
    }
  }
  final jpeg = img.encodeJpg(
    decoded,
    quality: 88,
    chroma: img.JpegChroma.yuv444,
  );
  return jpeg.length * 10 <= pngLength * 7 ? jpeg : null;
}

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../domain/entities/presentation.dart';
import 'wifi_slide_image.dart';

const _ioBatchSize = 8;
const _defaultMaxCacheEntries = 20;
const _defaultMaxCacheBytes = 1024 * 1024 * 1024; // 1 GiB

class PptxCache {
  PptxCache(
    this.directoryProvider, {
    this.maxEntries = _defaultMaxCacheEntries,
    this.maxBytes = _defaultMaxCacheBytes,
  });
  final Future<Directory> Function()? directoryProvider;
  final int maxEntries;
  final int maxBytes;

  Future<Directory> _root() async {
    final base =
        await (directoryProvider?.call() ?? getApplicationCacheDirectory());
    // Bump this namespace when the parser, bundled converter or output format changes.
    return Directory(p.join(base.path, 'pptx-26.8.2.2-v3'));
  }

  String _frameName(int index) =>
      'slide_${index.toString().padLeft(4, '0')}.png';

  Future<({List<Slide> slides, int transitionCount})?> restore(
    String key,
    Directory session,
    void Function() check,
  ) async {
    try {
      final entry = Directory(p.join((await _root()).path, key));
      final manifest = File(p.join(entry.path, 'slides.json'));
      if (!await manifest.exists()) return null;
      final data =
          jsonDecode(await manifest.readAsString()) as Map<String, dynamic>;
      final records = data['slides'] as List;
      final transitionCount = data['transitionCount'] as int;
      final slides = <Slide>[];
      final jobs = <_RestoreJob>[];
      var index = 0;
      for (final record in records.cast<Map<String, dynamic>>()) {
        final frames = <SlideFrame>[];
        for (final frame
            in (record['frames'] as List).cast<Map<String, dynamic>>()) {
          final name = _frameName(index++);
          final expectedSha = frame['sha256'] as String;
          final wifiSha = frame['wifiSha256'] as String?;
          final width = frame['width'] as int, height = frame['height'] as int;
          if (width <= 0 || height <= 0) return null;
          final targetPath = p.join(session.path, name);
          jobs.add((
            source: p.join(entry.path, name),
            target: targetPath,
            sha256: expectedSha,
            wifiSha256: wifiSha,
          ));
          frames.add(
            SlideFrame(
              fileName: name,
              path: targetPath,
              width: width,
              height: height,
            ),
          );
        }
        if (frames.isEmpty) return null;
        slides.add(
          Slide.withFrames(
            title: record['title'] as String,
            notes: record['notes'] as String,
            frames: frames,
          ),
        );
      }
      if (slides.isEmpty) return null;
      for (var offset = 0; offset < jobs.length; offset += _ioBatchSize) {
        check();
        final end = offset + _ioBatchSize < jobs.length
            ? offset + _ioBatchSize
            : jobs.length;
        final batch = jobs.sublist(offset, end);
        final ok = await Isolate.run(() => _restoreBatch(batch));
        if (!ok) return null;
      }
      check();
      await manifest.setLastModified(DateTime.now());
      return (slides: slides, transitionCount: transitionCount);
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  Future<void> store(
    String key,
    List<Slide> slides,
    void Function() check, {
    required int transitionCount,
  }) async {
    Directory? staging;
    try {
      final root = await (await _root()).create(recursive: true);
      staging = await root.createTemp('writing_');
      final jobs = <_StoreJob>[];
      var index = 0;
      for (final slide in slides) {
        for (final frame in slide.frames) {
          jobs.add((
            source: frame.path,
            target: p.join(staging.path, _frameName(index++)),
            width: frame.width,
            height: frame.height,
          ));
        }
      }
      final results = <_StoreResult>[];
      for (var offset = 0; offset < jobs.length; offset += _ioBatchSize) {
        check();
        final end = offset + _ioBatchSize < jobs.length
            ? offset + _ioBatchSize
            : jobs.length;
        final batch = jobs.sublist(offset, end);
        results.addAll(await Isolate.run(() => _storeBatch(batch)));
      }
      final manifest = <Map<String, Object>>[];
      var cursor = 0;
      for (final slide in slides) {
        final frames = <Map<String, Object>>[];
        for (var i = 0; i < slide.frames.length; i++) {
          final stored = results[cursor++];
          frames.add({
            'width': stored.width,
            'height': stored.height,
            'sha256': stored.sha256,
            'wifiSha256': ?stored.wifiSha256,
          });
        }
        manifest.add({
          'title': slide.title,
          'notes': slide.notes,
          'frames': frames,
        });
      }
      await File(p.join(staging.path, 'slides.json')).writeAsString(
        jsonEncode({'slides': manifest, 'transitionCount': transitionCount}),
      );
      check();
      final entry = Directory(p.join(root.path, key));
      // A previous incomplete/corrupt entry can be replaced. Open decks have
      // their own files, so eviction never removes files in use by a viewer.
      if (await entry.exists()) await entry.delete(recursive: true);
      await staging.rename(entry.path);
      staging = null;
      final rootPath = root.path;
      final entryLimit = maxEntries;
      final byteLimit = maxBytes;
      await Isolate.run(
        () => _evictOldEntries(rootPath, entryLimit, byteLimit),
      );
    } on FileSystemException {
      // Cache is optional, including on read-only or full volumes.
    } finally {
      if (staging != null) {
        try {
          await staging.delete(recursive: true);
        } on FileSystemException {
          // Another process or the OS can already have removed it.
        }
      }
    }
  }
}

typedef _RestoreJob = ({
  String source,
  String target,
  String sha256,
  String? wifiSha256,
});

typedef _StoreJob = ({String source, String target, int width, int height});

typedef _StoreResult = ({
  int width,
  int height,
  String sha256,
  String? wifiSha256,
});

// Keep isolate helpers top-level so closures never capture service state.
Future<bool> _restoreBatch(List<_RestoreJob> jobs) async {
  try {
    final outcomes = await Future.wait(
      jobs.map((job) async {
        final bytes = await File(job.source).readAsBytes();
        if (sha256.convert(bytes).toString() != job.sha256) return false;
        await File(job.target).writeAsBytes(bytes);
        final wifiChecksum = job.wifiSha256;
        if (wifiChecksum != null) {
          final optimized = await wifiSlideVariant(job.source).readAsBytes();
          if (sha256.convert(optimized).toString() != wifiChecksum) {
            return false;
          }
          await wifiSlideVariant(job.target).writeAsBytes(optimized);
        }
        return true;
      }),
    );
    return outcomes.every((ok) => ok);
  } on FileSystemException {
    return false;
  }
}

Future<List<_StoreResult>> _storeBatch(List<_StoreJob> jobs) => Future.wait(
  jobs.map((job) async {
    final bytes = await File(job.source).readAsBytes();
    final checksum = sha256.convert(bytes).toString();
    await File(job.target).writeAsBytes(bytes);
    final variant = wifiSlideVariant(job.source);
    String? wifiChecksum;
    if (await variant.exists()) {
      final optimized = await variant.readAsBytes();
      wifiChecksum = sha256.convert(optimized).toString();
      await wifiSlideVariant(job.target).writeAsBytes(optimized);
    }
    return (
      width: job.width,
      height: job.height,
      sha256: checksum,
      wifiSha256: wifiChecksum,
    );
  }),
);

Future<void> _evictOldEntries(
  String rootPath,
  int maxEntries,
  int maxBytes,
) async {
  try {
    final root = Directory(rootPath);
    final entries = <({Directory dir, DateTime used, int bytes})>[];
    await for (final dir in root.list(followLinks: false)) {
      if (dir is! Directory || p.basename(dir.path).startsWith('writing_')) {
        continue;
      }
      final stat = await File(p.join(dir.path, 'slides.json')).stat();
      if (stat.type != FileSystemEntityType.file) continue;
      var total = 0;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is File) {
          total += await entity.length();
        }
      }
      entries.add((dir: dir, used: stat.modified, bytes: total));
    }
    entries.sort((a, b) => b.used.compareTo(a.used));
    var keptEntries = 0;
    var keptBytes = 0;
    for (final entry in entries) {
      final keepNewest = keptEntries == 0;
      final fitsLimits =
          keptEntries < maxEntries && keptBytes + entry.bytes <= maxBytes;
      if (keepNewest || fitsLimits) {
        keptEntries++;
        keptBytes += entry.bytes;
      } else {
        try {
          await entry.dir.delete(recursive: true);
        } on FileSystemException {
          // Skip locked or already-removed entries.
        }
      }
    }
  } on FileSystemException {
    // Eviction is best-effort.
  }
}

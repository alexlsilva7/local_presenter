import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/data/services/import/pptx_cache.dart';
import 'package:local_presenter/data/services/import/wifi_slide_image.dart';
import 'package:local_presenter/domain/entities/presentation.dart';
import 'package:path/path.dart' as p;

void main() {
  test(
    'PptxCache stores and restores slides with wifi variants and rejects tampered cache',
    () async {
      final root = await Directory.systemTemp.createTemp('lp_cache_test_');
      addTearDown(() => root.delete(recursive: true));
      final cacheDir = await Directory(p.join(root.path, 'cache')).create();
      final sourceDir = await Directory(p.join(root.path, 'src')).create();
      final restoreDir = await Directory(p.join(root.path, 'dst')).create();

      final pngBytes = Uint8List.fromList(List<int>.generate(64, (i) => i));
      final wifiBytes = Uint8List.fromList(List<int>.generate(32, (i) => 255 - i));
      final srcPng = await File(
        p.join(sourceDir.path, 'slide_0000.png'),
      ).writeAsBytes(pngBytes);
      await wifiSlideVariant(srcPng.path).writeAsBytes(wifiBytes);

      final slides = [
        Slide(
          fileName: 'slide_0000.png',
          path: srcPng.path,
          width: 1920,
          height: 1080,
          title: 'Intro',
          notes: 'Nota 1',
        ),
      ];

      final cache = PptxCache(() async => cacheDir);
      await cache.store('preserveSteps_abc', slides, () {}, transitionCount: 2);

      final restored = await cache.restore(
        'preserveSteps_abc',
        restoreDir,
        () {},
      );
      expect(restored, isNotNull);
      expect(restored!.transitionCount, 2);
      expect(restored.slides.single.title, 'Intro');
      expect(restored.slides.single.notes, 'Nota 1');
      expect(
        await File(restored.slides.single.path).readAsBytes(),
        pngBytes,
      );
      expect(
        await wifiSlideVariant(restored.slides.single.path).readAsBytes(),
        wifiBytes,
      );

      // Tampering with cached bytes causes restore to return null (cache miss).
      final cachedFile = File(
        p.join(
          cacheDir.path,
          'pptx-26.8.2.2-v3',
          'preserveSteps_abc',
          'slide_0000.png',
        ),
      );
      await cachedFile.writeAsBytes(Uint8List.fromList([1, 2, 3]));
      final restoreDir2 = await Directory(p.join(root.path, 'dst2')).create();
      expect(
        await cache.restore('preserveSteps_abc', restoreDir2, () {}),
        isNull,
      );
    },
  );

  test(
    'PptxCache retains more than 5 entries by default and enforces maxEntries and maxBytes',
    () async {
      final root = await Directory.systemTemp.createTemp('lp_cache_evict_');
      addTearDown(() => root.delete(recursive: true));
      final cacheDir = await Directory(p.join(root.path, 'cache')).create();
      final sourceDir = await Directory(p.join(root.path, 'src')).create();
      final payload = Uint8List(1024);
      final srcFile = await File(
        p.join(sourceDir.path, 'slide_0000.png'),
      ).writeAsBytes(payload);
      final slide = Slide(
        fileName: 'slide_0000.png',
        path: srcFile.path,
        width: 1920,
        height: 1080,
        title: 'Slide',
      );

      final defaultCache = PptxCache(() async => cacheDir);
      expect(defaultCache.maxEntries, greaterThan(5));

      for (var i = 0; i < 7; i++) {
        await defaultCache.store('deck_$i', [slide], () {}, transitionCount: 0);
      }
      final namespaceDir = Directory(p.join(cacheDir.path, 'pptx-26.8.2.2-v3'));
      final keptAfter7 = await namespaceDir
          .list()
          .where((e) => e is Directory)
          .length;
      expect(keptAfter7, 7);

      // Enforce tight entry and byte limits while always preserving the newest entry.
      final tightCache = PptxCache(
        () async => cacheDir,
        maxEntries: 3,
        maxBytes: 2600,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await tightCache.store('deck_new', [slide], () {}, transitionCount: 0);
      final keptAfterTight = await namespaceDir
          .list()
          .where((e) => e is Directory)
          .toList();
      expect(keptAfterTight.length, lessThanOrEqualTo(2));
      expect(
        keptAfterTight.any((e) => p.basename(e.path) == 'deck_new'),
        isTrue,
      );
    },
  );
}

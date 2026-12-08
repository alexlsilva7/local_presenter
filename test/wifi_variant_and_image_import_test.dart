import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:local_presenter/data/services/import/image_slide_importer.dart';
import 'package:local_presenter/data/services/import/wifi_slide_image.dart';
import 'package:local_presenter/domain/entities/presentation.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'WifiVariantScheduler encodes BGRA pixels with accurate RGB channels and skips transparent frames',
    () async {
      final dir = await Directory.systemTemp.createTemp('lp_wifi_bgra_');
      addTearDown(() => dir.delete(recursive: true));

      const width = 960;
      const height = 700;
      final random = Random(42);
      // Fill BGRA buffer with strong red (R~210), medium green (G~100), low blue (B~30).
      final bgra = Uint8List(width * height * 4);
      for (var i = 0; i < bgra.length; i += 4) {
        final jitter = random.nextInt(20);
        bgra[i] = 20 + jitter; // B
        bgra[i + 1] = 90 + jitter; // G
        bgra[i + 2] = 200 + jitter; // R
        bgra[i + 3] = 255; // A
      }

      final dummyPng = await File(
        p.join(dir.path, 'slide_0000.png'),
      ).writeAsBytes(Uint8List(wifiImageThreshold + 100 * 1024));

      final scheduler = WifiVariantScheduler(concurrency: 2);
      scheduler.schedule(
        bgra,
        width: width,
        height: height,
        order: img.ChannelOrder.bgra,
        png: dummyPng,
        pngLength: await dummyPng.length(),
      );

      // Transparent image must NOT generate a .wifi.jpg variant.
      final transparentBgra = Uint8List.fromList(bgra);
      transparentBgra[3] = 128;
      final transparentPng = await File(
        p.join(dir.path, 'slide_0001.png'),
      ).writeAsBytes(Uint8List(wifiImageThreshold + 100 * 1024));
      scheduler.schedule(
        transparentBgra,
        width: width,
        height: height,
        order: img.ChannelOrder.bgra,
        png: transparentPng,
        pngLength: await transparentPng.length(),
      );

      await scheduler.drain();

      final variant = wifiSlideVariant(dummyPng.path);
      expect(await variant.exists(), isTrue);
      final decoded = img.decodeJpg(await variant.readAsBytes())!;
      expect((decoded.width, decoded.height), (width, height));
      final pixel = decoded.getPixel(width ~/ 2, height ~/ 2);
      // Confirm R > G > B (proving BGRA -> RGB channel order was preserved).
      expect(pixel.r, greaterThan(170));
      expect(pixel.g, inInclusiveRange(70, 140));
      expect(pixel.b, lessThan(70));

      expect(await wifiSlideVariant(transparentPng.path).exists(), isFalse);
      // No leftover .tmp files in directory.
      final temps = await dir
          .list()
          .where((e) => e.path.endsWith('.tmp'))
          .toList();
      expect(temps, isEmpty);
    },
  );

  test(
    'ImageSlideImporter keeps resized oversized JPEG as JPEG and preserves order across concurrent batch',
    () async {
      final dir = await Directory.systemTemp.createTemp('lp_img_batch_');
      addTearDown(() => dir.delete(recursive: true));
      final srcDir = await Directory(p.join(dir.path, 'src')).create();
      final outDir = await Directory(p.join(dir.path, 'out')).create();

      // Oversized 2400x1200 JPEG (exceeds 1920px).
      final bigPhoto = img.Image(width: 2400, height: 1200, numChannels: 3);
      img.fill(bigPhoto, color: img.ColorRgb8(40, 120, 200));
      final bigJpgPath = p.join(srcDir.path, '00_big_photo.jpg');
      await File(bigJpgPath).writeAsBytes(img.encodeJpg(bigPhoto, quality: 85));

      // Five fast-path images with distinct dimensions to verify order preservation.
      final paths = <String>[bigJpgPath];
      for (var i = 1; i <= 5; i++) {
        final w = 100 + i * 20;
        final h = 80 + i * 10;
        final small = img.Image(width: w, height: h, numChannels: 4);
        img.fill(small, color: img.ColorRgba8(i * 40, 100, 150, 255));
        final filePath = p.join(srcDir.path, '0${i}_slide.png');
        await File(filePath).writeAsBytes(img.encodePng(small));
        paths.add(filePath);
      }

      final importer = ImageSlideImporter();
      final updates = <ImportProgress>[];
      final slides = await importer.import(paths, outDir, updates.add, () {});

      expect(slides.length, 6);
      expect(slides.first.fileName, 'slide_0000.jpg');
      expect((slides.first.width, slides.first.height), (1920, 960));
      expect(slides.first.title, '00_big_photo');
      final decodedResized = img.decodeJpg(
        await File(slides.first.path).readAsBytes(),
      );
      expect(decodedResized, isNotNull);
      expect((decodedResized!.width, decodedResized.height), (1920, 960));

      for (var i = 1; i <= 5; i++) {
        expect(slides[i].title, '0${i}_slide');
        expect(slides[i].fileName, 'slide_${i.toString().padLeft(4, '0')}.png');
        expect((slides[i].width, slides[i].height), (100 + i * 20, 80 + i * 10));
      }
      expect(updates.last.completed, 6);
      expect(updates.last.total, 6);
    },
  );
}

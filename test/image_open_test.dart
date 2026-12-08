import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:local_presenter/data/repositories/presentation/presentation_repository_impl.dart';
import 'package:local_presenter/data/services/import/slide_import_service.dart';
import 'package:local_presenter/data/services/server/lan_server_service.dart';
import 'package:local_presenter/domain/entities/slide_annotation.dart';
import 'package:local_presenter/ui/presenter/widgets/lesson_export.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  test(
    'exported whiteboard includes annotations over its background',
    () async {
      final dir = await Directory.systemTemp.createTemp('presenter_export_');
      addTearDown(() => dir.delete(recursive: true));
      await exportLessonPage(
        dir,
        name: 'Quadro',
        frame: null,
        background: WhiteboardBackground.dark,
        placement: const WhiteboardImagePlacement(),
        marks: const [
          SlideAnnotation(AnnotationTool.line, [
            (x: .2, y: .5),
            (x: .8, y: .5),
          ]),
        ],
      );
      final bytes = await File('${dir.path}/Quadro.png').readAsBytes();
      final page = img.decodePng(bytes)!;
      expect((page.width, page.height), (1920, 1080));
      expect(page.getPixel(0, 0).r, 0x1A);
      final mark = page.getPixel(960, 540);
      expect(mark.r, greaterThan(mark.g));
      expect(mark.r, greaterThan(100));
    },
  );

  test('large opaque PNG keeps its master and serves smaller JPEG over LAN', () async {
    final dir = await Directory.systemTemp.createTemp('presenter_wifi_');
    final random = Random(100);
    final photo = img.Image(width: 960, height: 700, numChannels: 4);
    for (final pixel in photo) {
      final base = 30 + (pixel.x + pixel.y) % 180;
      pixel.setRgba(
        base + random.nextInt(24),
        base + random.nextInt(24),
        base + random.nextInt(24),
        255,
      );
    }
    final original = img.encodePng(photo);
    final source = await File('${dir.path}/foto.png').writeAsBytes(original);
    final repo = PresentationRepositoryImpl(
      SlideImportService(directoryProvider: () async => dir),
    );
    final server = LanServerService(
      repo,
      loadViewer: () async => {'flutter_bootstrap.js': Uint8List(0)},
    );
    final client = HttpClient();
    addTearDown(() async {
      client.close(force: true);
      await server.stop();
      await repo.close();
      await dir.delete(recursive: true);
    });
    final deck = (await repo.importFiles([source.path], (_) {})).getOrThrow();
    final slide = deck.slides.single;
    expect(await File(slide.path).readAsBytes(), original);
    repo.start();
    await server.start(preferredPort: 0);
    final request = await client.getUrl(
      Uri.parse(
        'http://127.0.0.1:${server.port}/slides/${deck.version}/${slide.fileName}',
      ),
    );
    final response = await request.close();
    expect(response.headers.contentType?.mimeType, 'image/jpeg');
    expect(response.contentLength, lessThan(original.length * .7));
    final received = await consolidateHttpClientResponseBytes(response);
    final jpeg = img.decodeJpg(received)!;
    expect((jpeg.width, jpeg.height), (960, 700));
  });
  test('JPEG stays byte-identical and available after the original is removed', () async {
    final bytes = base64Decode(
      '/9j/4AAQSkZJRgABAQEAYABgAAD/2wBDAAMCAgMCAgMDAwMEAwMEBQgFBQQEBQoHBwYIDAoMDAsKCwsNDhIQDQ4RDgsLEBYQERMUFRUVDA8XGBYUGBIUFRT/2wBDAQMEBAUEBQkFBQkUDQsNFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBT/wAARCAABAAIDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwD8qqKKKAP/2Q==',
    );
    final dir = await Directory.systemTemp.createTemp('presenter_jpeg_');
    final source = await File('${dir.path}/foto.jpeg').writeAsBytes(bytes);
    final repo = PresentationRepositoryImpl(
      SlideImportService(directoryProvider: () async => dir),
    );
    final server = LanServerService(
      repo,
      loadViewer: () async => {'flutter_bootstrap.js': Uint8List(0)},
    );
    final client = HttpClient();
    addTearDown(() async {
      client.close(force: true);
      await server.stop();
      await repo.close();
      await dir.delete(recursive: true);
    });
    final deck = (await repo.importFiles([source.path], (_) {})).getOrThrow();
    final slide = deck.slides.single;
    expect([slide.width, slide.height], [2, 1]);
    await source.delete();
    repo.start();
    await server.start(preferredPort: 0);
    final response = await (await client.getUrl(
      Uri.parse(
        'http://127.0.0.1:${server.port}/slides/${deck.version}/${slide.fileName}',
      ),
    )).close();
    expect(response.statusCode, 200);
    expect(response.headers.contentType?.mimeType, 'image/jpeg');
    expect(await response.expand((chunk) => chunk).toList(), bytes);
  });
}

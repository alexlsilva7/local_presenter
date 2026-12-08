import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/data/repositories/presentation/presentation_repository_impl.dart';
import 'package:local_presenter/data/services/import/slide_import_service.dart';
import 'package:local_presenter/data/services/server/lan_server_service.dart';
import 'package:local_presenter/domain/entities/presentation.dart';
import 'package:local_presenter/domain/entities/laser.dart';
import 'package:local_presenter/domain/entities/slide_annotation.dart';
import 'package:local_presenter/domain/entities/audience_navigation.dart';

class AnimatedBrowserImporter extends SlideImportService {
  AnimatedBrowserImporter()
    : super(directoryProvider: () async => Directory.systemTemp);
  @override
  Future<Presentation> demo(void Function(ImportProgress) progress) async {
    final original = await super.demo(progress);
    return Presentation(
      version: original.version,
      title: original.title,
      directory: original.directory,
      slides: [
        Slide.withFrames(
          title: 'Com etapas',
          frames: original.slides.take(3).map((s) => s.frames.single).toList(),
        ),
        original.slides.last,
      ],
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  test(
    'compiled viewer renders and reconnects within a logical slide',
    () async {
      final font = FontLoader('Inter')
        ..addFont(rootBundle.load('assets/fonts/Inter.ttf'));
      await font.load();
      final repo = PresentationRepositoryImpl(AnimatedBrowserImporter());
      final zip = ZipDecoder().decodeBytes(
        await File('assets/viewer.zip').readAsBytes(),
      );
      final server = LanServerService(
        repo,
        loadViewer: () async => {
          for (final file in zip.files)
            if (file.isFile) file.name: Uint8List.fromList(file.content),
        },
      );
      Process? browser;
      addTearDown(() async {
        browser?.kill();
        await server.stop();
        await repo.close();
      });
      final imported = await repo.loadDemo((_) {}, presentLocally: true);
      expect(
        imported.isSuccess(),
        isTrue,
        reason: imported.exceptionOrNull()?.toString(),
      );
      await server.start(preferredPort: 0);
      repo.shareCurrentPosition();
      final port = server.port;
      browser = await Process.start(
        'node',
        ['scripts/browser_steps.cjs', 'http://127.0.0.1:$port'],
        environment: {
          'PLAYWRIGHT_MODULE':
              Platform.environment['PLAYWRIGHT_MODULE'] ??
              Directory('scripts/browser/node_modules/playwright')
                  .absolute
                  .path,
        },
      );
      final errors = browser.stderr.transform(utf8.decoder).join();
      await for (final line
          in browser.stdout
              .transform(utf8.decoder)
              .transform(const LineSplitter())) {
        if (!line.startsWith('{')) continue;
        final command = jsonDecode(line) as Map<String, dynamic>;
        switch (command['command']) {
          case 'next':
            repo.next();
          case 'previous':
            repo.previous();
          case 'black':
            repo.toggleBlack();
          case 'review':
            repo.setNavigation(AudienceNavigation.review);
          case 'free':
            repo.setNavigation(AudienceNavigation.free);
          case 'live':
            repo.setNavigation(AudienceNavigation.live);
          case 'new-lesson':
            repo.end();
            repo.waitForStart();
            repo.start();
          case 'laser':
            repo.setLaser((x: .72, y: .60));
          case 'whiteboard':
            repo.toggleWhiteboard();
          case 'preview-move':
            final frame = repo.snapshot.annotationFrame!;
            final original = repo.annotations.marks(frame).single;
            repo.annotations.preview(
              frame,
              original.translated(0, -.25),
              replacing: original,
            );
          case 'cancel-move':
            repo.annotations.cancelPreview();
          case 'clear-annotations':
            repo.annotations.clear(repo.snapshot.annotationFrame!);
          case 'annotation':
            final filename = repo.snapshot.annotationFrame!;
            const mark = SlideAnnotation(AnnotationTool.line, [
              (x: .35, y: .77),
              (x: .65, y: .77),
            ], color: AnnotationColor.blue);
            repo.annotations.preview(filename, mark);
            await Future<void>.delayed(const Duration(milliseconds: 150));
            repo.annotations.add(filename, mark);
          case 'laser-trail':
            repo.setLaser((x: .38, y: .66), tracing: true);
            await Future<void>.delayed(const Duration(milliseconds: 65));
            repo.setLaser((x: .70, y: .66), tracing: true);
            await Future<void>.delayed(const Duration(milliseconds: 65));
            repo.setLaser((x: .70, y: .66));
          case 'laser-style':
            repo.setLaser(
              (x: .72, y: .60),
              appearance: (
                shape: LaserShape.crosshair,
                color: LaserColor.blue,
                size: LaserSize.large,
              ),
            );
          case 'restart':
            await server.stop();
            repo.selectSlide(0);
            repo.next();
            repo.next();
            await server.start(preferredPort: port);
          case 'disconnect':
            await server.stop();
          case 'reconnect':
            await server.start(preferredPort: port);
          case 'report':
            debugPrint(line);
          default:
            throw StateError('Unknown step test command: $command');
        }
      }
      expect(await browser.exitCode, 0, reason: await errors);
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/data/repositories/presentation/presentation_repository_impl.dart';
import 'package:local_presenter/data/services/import/slide_import_service.dart';
import 'package:local_presenter/data/services/server/lan_server_service.dart';
import 'package:local_presenter/domain/entities/appearance_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // These are real browser requests to the same HTTP service shipped in the app.
  HttpOverrides.global = null;
  test(
    'compiled web viewer renders, synchronizes and reconnects without CDN',
    () async {
      final font = FontLoader('Inter')
        ..addFont(rootBundle.load('assets/fonts/Inter.ttf'));
      await font.load();
      final importer = SlideImportService(
        directoryProvider: () async => Directory.systemTemp,
      );
      final repo = PresentationRepositoryImpl(importer);
      final appearance = ValueNotifier(AppearanceTheme.standard);
      final archive = ZipDecoder().decodeBytes(
        await File('assets/viewer.zip').readAsBytes(),
      );
      final server = LanServerService(
        repo,
        appearance: appearance,
        loadViewer: () async => {
          for (final file in archive.files)
            if (file.isFile) file.name: Uint8List.fromList(file.content),
        },
      );
      Process? browser;
      addTearDown(() async {
        browser?.kill();
        await server.stop();
        await repo.close();
        appearance.dispose();
      });
      final imported = await repo.loadDemo((_) {});
      expect(imported.isSuccess(), isTrue);
      await server.start(preferredPort: 0);
      final port = server.port;
      browser = await Process.start(
        'node',
        ['scripts/browser_smoke.cjs', 'http://127.0.0.1:$port'],
        environment: {
          'PLAYWRIGHT_MODULE':
              Platform.environment['PLAYWRIGHT_MODULE'] ??
              Directory('scripts/browser/node_modules/playwright')
                  .absolute
                  .path,
        },
      );
      final stderr = browser.stderr.transform(utf8.decoder).join();
      await for (final line
          in browser.stdout
              .transform(utf8.decoder)
              .transform(const LineSplitter())) {
        if (!line.startsWith('{')) {
          debugPrint(line);
          continue;
        }
        final command = jsonDecode(line) as Map<String, dynamic>;
        switch (command['command']) {
          case 'start':
            repo.start();
          case 'changeTheme':
            appearance.value = AppearanceTheme.violetPink;
          case 'restoreTheme':
            appearance.value = AppearanceTheme.standard;
          case 'wait':
            repo.waitForStart();
          case 'next':
            repo.selectSlide(repo.snapshot.slideIndex + 1);
          case 'black':
            repo.toggleBlack();
          case 'restart':
            await server.stop();
            repo.selectSlide(3);
            await server.start(preferredPort: port);
            expect(server.port, port);
          case 'replace':
            final image = repo.snapshot.currentFrame!.path;
            final replacement = await repo.importFiles(
              [image],
              (_) {},
              presentLocally: true,
            );
            expect(replacement.isSuccess(), isTrue);
            expect(server.port, port);
          case 'end':
            repo.end();
          case 'report':
            debugPrint(jsonEncode(command));
          default:
            throw StateError('Unknown test command: $command');
        }
      }
      expect(await browser.exitCode, 0, reason: await stderr);
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

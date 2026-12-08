import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/core/exceptions/app_exception.dart';
import 'package:local_presenter/data/services/import/libreoffice_service.dart';
import 'package:path/path.dart' as p;

String dartExecutable() {
  var dir = File(Platform.resolvedExecutable).parent;
  while (dir.path != dir.parent.path) {
    final dart = File(
      p.join(
        dir.path,
        'dart-sdk',
        'bin',
        Platform.isWindows ? 'dart.exe' : 'dart',
      ),
    );
    if (dart.existsSync()) return dart.path;
    dir = dir.parent;
  }
  throw StateError('Dart SDK not found beside Flutter test engine');
}

void main() {
  late Directory dir;
  late File input;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('lp_converter_test_');
    input = await File(p.join(dir.path, 'aula com acentos ç.pptx'))
        .writeAsString('fixture');
  });
  tearDown(() async {
    await dir.delete(recursive: true);
  });
  LibreOfficeService service(
    String mode, {
    Duration timeout = const Duration(seconds: 20),
    Future<Directory> Function()? profileDirectoryProvider,
  }) => LibreOfficeService(
    executable: dartExecutable(),
    timeout: timeout,
    argumentsPrefix: [
      File('test/fixtures/converter_process.dart').absolute.path,
      mode,
    ],
    profileDirectoryProvider: profileDirectoryProvider,
  );
  test('missing runtime produces an actionable error', () async {
    final converter = LibreOfficeService(
      executable: p.join(dir.path, 'missing.exe'),
    );
    await expectLater(
      converter.convert(input, dir, isCancelled: () => false),
      throwsA(isA<AppException>()),
    );
  });
  test(
    'separate arguments preserve paths and validate the PDF output',
    () async {
      final file = await service('success')
          .convert(input, dir, isCancelled: () => false);
      expect(file.path, endsWith('aula com acentos ç.pdf'));
      expect(await file.readAsString(), '%PDF-converter-test');
    },
  );
  test('nonzero exit and absent output both fail', () async {
    for (final mode in ['fail', 'empty']) {
      await expectLater(
        service(mode).convert(input, dir, isCancelled: () => false),
        throwsA(isA<AppException>()),
      );
    }
  });
  test(
    'timeout kills owned processes and permits a subsequent conversion',
    () async {
      final converter = service('wait', timeout: const Duration(seconds: 2));
      await expectLater(
        converter.convert(input, dir, isCancelled: () => false),
        throwsA(isA<AppException>()),
      );
      final pid = int.parse(
        await File(p.join(dir.path, 'pdf', 'child.pid')).readAsString(),
      );
      if (Platform.isWindows) {
        final result = await Process.run(
          p.join(
            Platform.environment['SystemRoot']!,
            'System32',
            'tasklist.exe',
          ),
          ['/FI', 'PID eq $pid', '/FO', 'CSV', '/NH'],
        );
        expect(result.stdout.toString(), isNot(contains('"$pid"')));
      }
      expect(
        await service('success').convert(input, dir, isCancelled: () => false),
        isA<File>(),
      );
    },
  );
  test('cancellation waits for termination before returning', () async {
    final converter = service('wait');
    var cancelled = false;
    final operation = converter.convert(
      input,
      dir,
      isCancelled: () => cancelled,
    );
    final ready = File(p.join(dir.path, 'pdf', 'child.pid'));
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (!await ready.exists()) {
      if (DateTime.now().isAfter(deadline)) fail('Subprocess did not start');
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    cancelled = true;
    converter.cancel();
    await expectLater(operation, throwsA(isA<ImportCancelled>()));
    expect(
      await service('success').convert(input, dir, isCancelled: () => false),
      isA<File>(),
    );
  });
  test(
    'disables bundled extensions, reuses persistent profile, cleans stale lock and recovers from corrupt profile',
    () async {
      final persistentProfile = Directory(p.join(dir.path, 'shared_profile'));
      final work1 = await Directory(p.join(dir.path, 'work1')).create();
      final work2 = await Directory(p.join(dir.path, 'work2')).create();

      // Seed a stale lock and an initialized profile marker + corrupt marker.
      await Directory(
        p.join(persistentProfile.path, 'user'),
      ).create(recursive: true);
      final registry = File(
        p.join(persistentProfile.path, 'user', 'registrymodifications.xcu'),
      );
      await registry.writeAsString('<oor:items/>');
      final staleLock = File(p.join(persistentProfile.path, '.lock'));
      await staleLock.writeAsString('stale');

      final inspector = service(
        'inspect',
        profileDirectoryProvider: () async => persistentProfile,
      );
      await inspector.convert(input, work1, isCancelled: () => false);
      expect(await staleLock.exists(), isFalse);

      final recordedArgs = (await File(
        p.join(work1.path, 'pdf', 'args.txt'),
      ).readAsString()).split('\n');
      final userArg = recordedArgs.firstWhere(
        (a) => a.startsWith('-env:UserInstallation='),
      );
      final extArg = recordedArgs.firstWhere(
        (a) => a.startsWith('-env:BUNDLED_EXTENSIONS='),
      );
      expect(
        p.normalize(
          Directory.fromUri(
            Uri.parse(userArg.substring('-env:UserInstallation='.length)),
          ).path,
        ),
        p.normalize(persistentProfile.path),
      );
      final extDir = Directory.fromUri(
        Uri.parse(extArg.substring('-env:BUNDLED_EXTENSIONS='.length)),
      );
      expect(await extDir.exists(), isTrue);
      expect(await extDir.list().isEmpty, isTrue);

      // Corrupt profile triggers one automatic clean retry.
      final corruptMarker = File(
        p.join(persistentProfile.path, 'corrupt.marker'),
      );
      await corruptMarker.writeAsString('bad');
      final recovering = service(
        'fail_if_corrupt_profile',
        profileDirectoryProvider: () async => persistentProfile,
      );
      final recovered = await recovering.convert(
        input,
        work2,
        isCancelled: () => false,
      );
      expect(await recovered.exists(), isTrue);
      expect(await corruptMarker.exists(), isFalse);
    },
  );
}

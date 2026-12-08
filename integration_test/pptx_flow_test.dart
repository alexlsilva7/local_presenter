import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:local_presenter/data/services/import/slide_import_service.dart';
import 'package:local_presenter/data/services/import/libreoffice_service.dart';
import 'package:local_presenter/domain/entities/presentation.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Real PPTX: 18 logical slides, 27 rendered states', (
    tester,
  ) async {
    final input =
        Platform.environment['PPTX_FIXTURE'] ??
        File('test/fixtures/transactions.pptx').absolute.path;
    final output = await Directory('build/verification/pptx')
        .create(recursive: true);
    final session = await Directory.systemTemp.createTemp(
      'presenter_roundtrip_',
    );
    final importer = SlideImportService(
      directoryProvider: () async => session,
      converter: LibreOfficeService(
        executable: Platform.environment['LOCAL_PRESENTER_TEST_CONVERTER'],
      ),
    );
    final phases = <ImportProgress>[];
    try {
      final deck = await tester.runAsync(
        () => importer.importFiles([input], phases.add),
      );
      expect(deck!.slides.length, 18);
      expect(deck.slides.map((s) => s.frames.length), [
        1,
        4,
        3,
        1,
        1,
        1,
        1,
        1,
        1,
        1,
        1,
        1,
        1,
        1,
        3,
        3,
        1,
        1,
      ]);
      expect(deck.slides.expand((s) => s.frames).length, 27);
      expect(
        phases.map((p) => p.stage).toSet(),
        containsAll([
          'Analisando apresentação',
          'Convertendo apresentação',
          'Preparando imagens',
        ]),
      );
      await tester.runAsync(
        () => importer.waitForBackgroundWork(deck.directory),
      );
      for (var s = 0; s < deck.slides.length; s++) {
        final slide = deck.slides[s];
        for (var f = 0; f < slide.frames.length; f++) {
          final frame = slide.frames[f];
          expect([frame.width, frame.height], [1920, 1080]);
          await File(frame.path)
              .copy('${output.path}/slide_${s + 1}_step_$f.png');
        }
      }
      // The original repeats an appear command on its third click. Keep that
      // navigation position even though the rendered pixels are identical.
      final repeated = deck.slides[1].frames;
      expect(
        await File(repeated[2].path).readAsBytes(),
        await File(repeated[3].path).readAsBytes(),
      );
      final reopen = SlideImportService(
        directoryProvider: () async => session,
        converter: LibreOfficeService(executable: '${session.path}/absent.exe'),
      );
      try {
        final restored = await tester.runAsync(
          () => reopen.importFiles([input], (_) {}),
        );
        expect(restored!.version, isNot(deck.version));
        expect(
          restored.slides.map((s) => s.frames.length),
          deck.slides.map((s) => s.frames.length),
        );
        expect(
          await File(restored.slides.last.path).readAsBytes(),
          await File(deck.slides.last.path).readAsBytes(),
        );
      } finally {
        await tester.runAsync(reopen.close);
      }
    } finally {
      await tester.runAsync(importer.close);
      await session.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 8)));
}

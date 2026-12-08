import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';
import 'package:local_presenter/data/repositories/presentation/presentation_repository_impl.dart';
import 'package:local_presenter/data/services/import/libreoffice_service.dart';
import 'package:local_presenter/data/services/import/slide_import_service.dart';
import 'package:local_presenter/core/exceptions/unsupported_pptx_effects.dart';

import 'pptx_parser_test.dart' as parser_fixture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('PPTX failures and cancellation preserve the previous deck and permit retry', () async {
    final dir = await Directory.systemTemp.createTemp('lp_pptx_failure_');
    final importer = SlideImportService(
      directoryProvider: () async => dir,
      converter: LibreOfficeService(executable: '${dir.path}/missing.exe'),
    );
    final repo = PresentationRepositoryImpl(importer);
    addTearDown(() async {
      await repo.close();
      await dir.delete(recursive: true);
    });
    expect((await repo.loadDemo((_) {})).isSuccess(), isTrue);
    repo.start();
    repo.selectSlide(2);
    final original = repo.snapshot.presentation;
    final shared = repo.audienceSnapshot;
    final invalid = await File('${dir.path}/invalid.pptx')
        .writeAsString('invalid');
    final source = File('test/fixtures/transactions.pptx').absolute.path;
    for (final paths in [
      [invalid.path],
      [source, source],
      [source, 'image.png'],
      [source],
    ]) {
      final result = await repo.importFiles(paths, (_) {});
      expect(result.isError(), isTrue);
      expect(repo.snapshot.presentation, same(original));
    }
    final incompatibleBytes = parser_fixture.mutate(
      await File(source).readAsBytes(),
      'ppt/slides/slide2.xml',
      (document) {
        document
            .findAllElements('cTn', namespaceUri: parser_fixture.ns)
            .firstWhere((element) => element.getAttribute('presetID') != null)
            .setAttribute('presetID', '2');
      },
    );
    final incompatible = await File('${dir.path}/unsupported.pptx')
        .writeAsBytes(incompatibleBytes);
    final compatibility = await repo.importFiles([incompatible.path], (_) {});
    // The typed diagnostic must survive the background-isolate boundary.
    expect(compatibility.exceptionOrNull(), isA<UnsupportedPptxEffects>());
    expect(repo.snapshot.presentation, same(original));
    final cancelled = await repo.importFiles([
      source,
    ], (_) => repo.cancelImport());
    expect(cancelled.isError(), isTrue);
    expect(repo.snapshot.presentation, same(original));
    expect(repo.audienceSnapshot, same(shared));
    // Failed import directories are removed. Only the original demo remains.
    final prepared = Directory('${dir.path}/local_presenter');
    expect((await prepared.list().toList()).length, 1);
    expect((await repo.loadDemo((_) {})).isSuccess(), isTrue);
    expect(repo.snapshot.presentation, isNot(same(original)));
  });
}

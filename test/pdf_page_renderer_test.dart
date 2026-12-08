import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/data/services/import/pdf_page_renderer.dart';
import 'package:pdfrx/pdfrx.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'PDF renders the selected page and its neighbors before the backlog',
    () async {
      final directory = await Directory.systemTemp.createTemp('pdf_priority_');
      addTearDown(() => directory.delete(recursive: true));
      final order = <int>[];
      final firstPage = Completer<void>();
      final nextPage = Completer<void>();
      final renderingNextPage = Completer<void>();
      final document = _Document([
        for (var index = 0; index < 7; index++)
          _Page(() async {
            order.add(index);
            if (index == 0) await firstPage.future;
            if (index == 6) {
              renderingNextPage.complete();
              await nextPage.future;
            }
          }),
      ]);
      final renderer = PdfPageRenderer(document, directory);
      final done = renderer.run();
      renderer.slides[2].preparation!.prioritize();
      renderer.slides[5].preparation!.prioritize();
      firstPage.complete();

      await renderingNextPage.future;
      expect(await renderer.slides[5].preparation!.ready, isTrue);
      renderer.slides[2].preparation!.prioritize();
      renderer.slides[5].preparation!.prioritize();
      nextPage.complete();

      await done;
      expect(order, [0, 5, 6, 4, 1, 2, 3]);
      expect(
        renderer.slides.every((slide) => slide.preparation!.result == true),
        isTrue,
      );
    },
  );

  test(
    'PDF renderer cancellation finishes cleanly and marks unrendered pages false',
    () async {
      final directory = await Directory.systemTemp.createTemp('pdf_cancel_');
      addTearDown(() => directory.delete(recursive: true));
      final secondStarted = Completer<void>();
      final releaseSecond = Completer<void>();
      final document = _Document([
        _Page(() async {}),
        _Page(() async {
          secondStarted.complete();
          await releaseSecond.future;
        }),
        _Page(() async {}),
      ]);
      final renderer = PdfPageRenderer(document, directory);
      final done = renderer.run();
      await secondStarted.future;
      expect(await renderer.slides[0].preparation!.ready, isTrue);
      renderer.cancel();
      releaseSecond.complete();
      await done;
      expect(renderer.isCancelled, isTrue);
      expect(renderer.slides[2].preparation!.result, isFalse);
    },
  );
}

class _Document extends Fake implements PdfDocument {
  _Document(this.pages);

  @override
  final List<PdfPage> pages;

  @override
  Future<void> dispose() async {}
}

class _Page extends Fake implements PdfPage {
  _Page(this.onRender);

  final Future<void> Function() onRender;

  @override
  double get width => 1;

  @override
  double get height => 1;

  @override
  Future<PdfImage?> render({
    int x = 0,
    int y = 0,
    int? width,
    int? height,
    double? fullWidth,
    double? fullHeight,
    int? backgroundColor,
    PdfPageRotation? rotationOverride,
    PdfAnnotationRenderingMode annotationRenderingMode =
        PdfAnnotationRenderingMode.annotationAndForms,
    int flags = PdfPageRenderFlags.none,
    PdfPageRenderCancellationToken? cancellationToken,
    PdfPageRenderPriority? priority,
  }) async {
    await onRender();
    return PdfImage.createFromBgraData(Uint8List(4), width: 1, height: 1);
  }
}

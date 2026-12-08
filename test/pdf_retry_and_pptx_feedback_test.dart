import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/data/repositories/presentation/presentation_repository_impl.dart';
import 'package:local_presenter/data/repositories/projection/projection_repository_impl.dart';
import 'package:local_presenter/data/services/import/libreoffice_service.dart';
import 'package:local_presenter/data/services/import/pdf_page_renderer.dart';
import 'package:local_presenter/data/services/import/pdf_slide_importer.dart';
import 'package:local_presenter/data/services/import/pptx_slide_importer.dart';
import 'package:local_presenter/data/services/import/slide_import_service.dart';
import 'package:local_presenter/domain/entities/pptx_import.dart';
import 'package:local_presenter/domain/entities/presentation.dart';
import 'package:local_presenter/ui/presenter/presenter_view_model.dart';
import 'package:local_presenter/ui/presenter/widgets/import_panel.dart';
import 'package:local_presenter/ui/presenter/widgets/slide_preview.dart';
import 'package:pdfrx/pdfrx.dart';

import 'projection_test.dart' as fakes;

final Uint8List _png1x1 = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

class _FakeDocument extends Fake implements PdfDocument {
  _FakeDocument(this.pages);

  @override
  final List<PdfPage> pages;

  @override
  Future<void> dispose() async {}
}

class _FakePage extends Fake implements PdfPage {
  _FakePage({this.fail = false});
  bool fail;

  @override
  double get width => 160;

  @override
  double get height => 90;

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
    if (fail) return null;
    return PdfImage.createFromBgraData(Uint8List(4), width: 1, height: 1);
  }
}

class _FakeLibreOfficeService extends LibreOfficeService {
  int convertCalls = 0;

  @override
  Future<File> convert(
    File input,
    Directory work, {
    required bool Function() isCancelled,
  }) async {
    convertCalls++;
    final out = File('${work.path}${Platform.pathSeparator}converted.pdf');
    await out.writeAsString('%PDF-fake');
    return out;
  }
}

class _FakePdfSlideImporter extends PdfSlideImporter {
  _FakePdfSlideImporter(this.pngBytes, {this.deferRemaining});
  final Uint8List pngBytes;
  final Completer<void>? deferRemaining;
  Future<void> _background = Future.value();

  @override
  Future<void> whenIdle([String? directory]) => _background;

  @override
  Future<List<Slide>> renderStates(
    String path,
    Directory directory,
    int expectedCount,
    void Function(ImportProgress) progress,
    void Function() check, {
    Future<void> Function(List<Slide> rendered, bool Function() isCancelled)?
    onCompleted,
    Future<void> Function()? onDispose,
  }) async {
    check();
    progress(ImportProgress(0, expectedCount));
    final slides = <Slide>[];
    for (var i = 0; i < expectedCount; i++) {
      final prep = PagePreparation(null);
      final name = 'slide_${i.toString().padLeft(4, '0')}.png';
      final file = File('${directory.path}${Platform.pathSeparator}$name');
      slides.add(
        Slide(
          fileName: name,
          path: file.path,
          width: 1920,
          height: 1080,
          title: 'Slide ${i + 1}',
          preparation: prep,
        ),
      );
    }
    await File(slides.first.path).writeAsBytes(pngBytes);
    slides.first.preparation!.finish(true);
    progress(ImportProgress(1, expectedCount));

    Future<void> finishRest() async {
      try {
        if (deferRemaining != null) await deferRemaining!.future;
        for (var i = 1; i < slides.length; i++) {
          await File(slides[i].path).writeAsBytes(pngBytes);
          slides[i].preparation!.finish(true);
        }
        await onCompleted?.call(slides, () => false);
      } finally {
        await onDispose?.call();
      }
    }

    if (deferRemaining == null) {
      await finishRest();
      _background = Future.value();
    } else {
      _background = finishRest();
    }
    return slides;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PDF page retry recovery and SlidePreview', () {
    test(
      'PagePreparation.retry() and PdfPageRenderer retry recover from failed page render',
      () async {
        final dir = await Directory.systemTemp.createTemp('lp_pdf_retry_');
        addTearDown(() => dir.delete(recursive: true));
        final png = _png1x1;

        final doc = _FakeDocument([
          _FakePage(fail: false),
          _FakePage(fail: true),
        ]);
        var retryAttempts = 0;
        final renderer = PdfPageRenderer(
          doc,
          dir,
          retryPage: (index, slide) async {
            retryAttempts++;
            if (retryAttempts == 1) return false;
            await File(slide.path).writeAsBytes(png);
            return true;
          },
        );
        await renderer.run();

        final secondPrep = renderer.slides[1].preparation!;
        expect(secondPrep.result, isFalse);
        expect(secondPrep.canRetry, isTrue);

        // First retry returns false -> remains retryable.
        expect(await secondPrep.retry(), isFalse);
        expect(secondPrep.result, isFalse);
        expect(secondPrep.canRetry, isTrue);

        // Second retry succeeds -> result == true, canRetry == false, file exists.
        expect(await secondPrep.retry(), isTrue);
        expect(secondPrep.result, isTrue);
        expect(secondPrep.canRetry, isFalse);
        expect(await File(renderer.slides[1].path).exists(), isTrue);
      },
    );

    testWidgets(
      'SlidePreview shows retry button when !thumbnail && canRetry and recovers to rendered image on tap',
      (tester) async {
        final dir = Directory.systemTemp.createTempSync('lp_preview_retry_');
        addTearDown(() => dir.deleteSync(recursive: true));
        final png = _png1x1;
        final target = File('${dir.path}${Platform.pathSeparator}page.png');

        final prep = PagePreparation(
          null,
          onRetry: () async {
            target.writeAsBytesSync(png);
            return true;
          },
        );
        prep.finish(false);

        final slide = Slide(
          fileName: 'page.png',
          path: target.path,
          width: 160,
          height: 90,
          title: 'Página 2',
          preparation: prep,
        );

        // Thumbnail mode hides the retry button.
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SlidePreview(slide: slide, thumbnail: true),
            ),
          ),
        );
        expect(find.text('Falha ao preparar Página 2'), findsOneWidget);
        expect(find.text('Tentar renderizar novamente'), findsNothing);

        // Main preview shows retry button and recovers to Image on tap.
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SlidePreview(slide: slide, thumbnail: false),
            ),
          ),
        );
        final retryButton = find.text('Tentar renderizar novamente');
        expect(retryButton, findsOneWidget);

        await tester.tap(retryButton);
        await tester.pumpAndSettle();

        expect(prep.result, isTrue);
        expect(find.text('Tentar renderizar novamente'), findsNothing);
        expect(find.byType(Image), findsOneWidget);
      },
    );
  });

  group('PPTX first-open progress feedback and elapsed timer', () {
    test(
      'PptxSlideImporter emits first-open detail and showElapsed: true on cache miss, and skips conversion on cache hit',
      () async {
        final dir = await Directory.systemTemp.createTemp('lp_pptx_feedback_');
        addTearDown(() => dir.delete(recursive: true));
        final cacheDir = Directory('${dir.path}${Platform.pathSeparator}cache');
        final outDir1 = Directory('${dir.path}${Platform.pathSeparator}out1');
        final outDir2 = Directory('${dir.path}${Platform.pathSeparator}out2');
        await cacheDir.create();
        await outDir1.create();
        await outDir2.create();

        final png = _png1x1;
        final converter = _FakeLibreOfficeService();
        final importer = PptxSlideImporter(
          converter: converter,
          pdfImporter: _FakePdfSlideImporter(png),
          directoryProvider: () async => cacheDir,
        );

        final firstProgress = <ImportProgress>[];
        final source = File('test/fixtures/transactions.pptx').absolute.path;
        final slides1 = await importer.import(
          source,
          outDir1,
          PptxImportMode.preserveSteps,
          firstProgress.add,
          () {},
          () => false,
        );
        expect(slides1, isNotEmpty);
        expect(converter.convertCalls, 1);

        const expectedDetail =
            'Primeira abertura deste PPTX — nas próximas vezes abrirá em segundos.';
        final detailed = firstProgress
            .where((p) => p.showElapsed && p.detail == expectedDetail)
            .toList();
        expect(detailed, isNotEmpty);
        expect(
          detailed.any((p) => p.stage == 'Convertendo apresentação'),
          isTrue,
        );
        expect(detailed.any((p) => p.total > 0), isTrue);

        // Second open hits the cache without running LibreOffice.
        final secondProgress = <ImportProgress>[];
        final slides2 = await importer.import(
          source,
          outDir2,
          PptxImportMode.preserveSteps,
          secondProgress.add,
          () {},
          () => false,
        );
        expect(slides2.length, slides1.length);
        expect(converter.convertCalls, 1);
        expect(secondProgress.any((p) => p.showElapsed), isFalse);
      },
    );

    test(
      'PptxSlideImporter opens on first slide, deduplicates repeated steps and caches in background',
      () async {
        final dir = await Directory.systemTemp.createTemp('lp_pptx_prog_');
        addTearDown(() => dir.delete(recursive: true));
        final cacheDir = await Directory(
          '${dir.path}${Platform.pathSeparator}cache',
        ).create();
        final outDir1 = await Directory(
          '${dir.path}${Platform.pathSeparator}out1',
        ).create();
        final outDir2 = await Directory(
          '${dir.path}${Platform.pathSeparator}out2',
        ).create();

        final releaseBg = Completer<void>();
        final converter = _FakeLibreOfficeService();
        final pdfImporter = _FakePdfSlideImporter(
          _png1x1,
          deferRemaining: releaseBg,
        );
        final importer = PptxSlideImporter(
          converter: converter,
          pdfImporter: pdfImporter,
          directoryProvider: () async => cacheDir,
        );
        final source = File('test/fixtures/transactions.pptx').absolute.path;

        // Returns as soon as slide 1 is ready, while remaining slides are pending.
        final slides = await importer.import(
          source,
          outDir1,
          PptxImportMode.preserveSteps,
          (_) {},
          () {},
          () => false,
        );
        expect(slides.length, 18);
        expect(slides.first.preparation?.result, isTrue);
        expect(slides.last.frames.first.preparation?.result, isNull);
        // Repeated step on slide 2 shares the same deduplicated frame path.
        expect(slides[1].frames.length, 4);
        expect(slides[1].frames[2].path, slides[1].frames[3].path);

        // Complete background rendering and background cache persistence.
        releaseBg.complete();
        await pdfImporter.whenIdle();
        expect(slides.last.frames.first.preparation?.result, isTrue);
        expect(
          await Directory(
            '${outDir1.path}${Platform.pathSeparator}conversion',
          ).exists(),
          isFalse,
        );

        // Subsequent open hits the background-stored cache without LibreOffice.
        final cached = await importer.import(
          source,
          outDir2,
          PptxImportMode.preserveSteps,
          (_) {},
          () {},
          () => false,
        );
        expect(cached.length, 18);
        expect(converter.convertCalls, 1);
      },
    );

    testWidgets(
      'ImportPanel shows detail and live elapsed timer when progress.showElapsed is true',
      (tester) async {
        const progress = ImportProgress(
          0,
          0,
          stage: 'Convertendo apresentação',
          detail:
              'Primeira abertura deste PPTX — nas próximas vezes abrirá em segundos.',
          showElapsed: true,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ImportPanel(
                recents: const [],
                busy: true,
                progress: progress,
                ended: false,
                onChoose: () {},
                onDemo: () {},
                onPaths: (_) {},
                onCancel: () {},
                onOpenRecent: (_) {},
                onRemoveRecent: (_) {},
              ),
            ),
          ),
        );

        expect(find.text('Convertendo apresentação…'), findsOneWidget);
        expect(
          find.text(
            'Primeira abertura deste PPTX — nas próximas vezes abrirá em segundos.',
          ),
          findsOneWidget,
        );
        expect(find.text('Tempo decorrido: 00:00'), findsOneWidget);

        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 1100)),
        );
        await tester.pump(const Duration(seconds: 1));
        expect(
          find.textContaining(RegExp(r'^Tempo decorrido: 00:0[1-9]$')),
          findsOneWidget,
        );

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });

  group('CLI initialPaths loading and missing-path error handling', () {
    test(
      'PresenterViewModel.initialize loads valid initialPaths and surfaces error on missing paths',
      () async {
        final dir = await Directory.systemTemp.createTemp('lp_cli_init_');
        addTearDown(() => dir.delete(recursive: true));
        final png = _png1x1;
        final validFile = File('${dir.path}${Platform.pathSeparator}slide.png');
        await validFile.writeAsBytes(png);

        final importer = SlideImportService(directoryProvider: () async => dir);

        // Valid CLI path loads presentation and opens live panel.
        final repoOk = PresentationRepositoryImpl(importer);
        final hostOk = fakes.WindowHost();
        final sharingOk = fakes.Sharing();
        final vmOk = PresenterViewModel(
          repoOk,
          sharingOk,
          ProjectionRepositoryImpl(repoOk, hostOk),
        );
        addTearDown(() async {
          await vmOk.shutdown();
          hostOk.dispose();
          sharingOk.dispose();
        });
        await vmOk.initialize(initialPaths: [validFile.path]);
        expect(vmOk.error, isNull);
        expect(vmOk.panel, PresenterPanel.live);
        expect(vmOk.presentation, isNotNull);
        expect(vmOk.presentation!.slides.length, 1);

        // Single missing path reports clear error and stays on home.
        final missing1 = '${dir.path}${Platform.pathSeparator}missing1.pdf';
        final repoMissing = PresentationRepositoryImpl(importer);
        final hostMissing = fakes.WindowHost();
        final sharingMissing = fakes.Sharing();
        final vmMissing = PresenterViewModel(
          repoMissing,
          sharingMissing,
          ProjectionRepositoryImpl(repoMissing, hostMissing),
        );
        addTearDown(() async {
          await vmMissing.shutdown();
          hostMissing.dispose();
          sharingMissing.dispose();
        });
        await vmMissing.initialize(initialPaths: [missing1]);
        expect(vmMissing.error, 'Arquivo não encontrado: $missing1');
        expect(vmMissing.panel, PresenterPanel.home);
        expect(vmMissing.presentation, isNull);

        // Multiple missing paths report pluralized error.
        final missing2 = '${dir.path}${Platform.pathSeparator}missing2.pdf';
        await vmMissing.initialize(initialPaths: [validFile.path, missing1, missing2]);
        expect(
          vmMissing.error,
          'Arquivos não encontrados: $missing1, $missing2',
        );
      },
    );
  });
}

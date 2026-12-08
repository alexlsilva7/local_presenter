import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/data/repositories/presentation/presentation_repository_impl.dart';
import 'package:local_presenter/data/repositories/projection/projection_repository_impl.dart';
import 'package:local_presenter/data/services/clipboard/clipboard_image_service.dart';
import 'package:local_presenter/data/services/import/slide_import_service.dart';
import 'package:local_presenter/data/services/server/audience_snapshot_message.dart';
import 'package:local_presenter/domain/entities/audience_navigation.dart';
import 'package:local_presenter/domain/entities/pptx_import.dart';
import 'package:local_presenter/domain/entities/presentation.dart';
import 'package:local_presenter/ui/presenter/presenter_view_model.dart';
import 'package:local_presenter/ui/presenter/widgets/import_panel.dart';

import 'projection_test.dart' as fakes;

final Uint8List _png1x1 = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

class _FastReorderImporter extends SlideImportService {
  _FastReorderImporter(this._dir) : super(directoryProvider: () async => _dir);
  final Directory _dir;

  @override
  Future<Presentation> demo(void Function(ImportProgress) progress) async {
    final slides = <Slide>[];
    for (var i = 0; i < 4; i++) {
      final name = 'demo_$i.png';
      final file = File('${_dir.path}${Platform.pathSeparator}$name')
        ..writeAsBytesSync(_png1x1);
      slides.add(
        Slide(
          fileName: name,
          path: file.path,
          width: 1600,
          height: 900,
          title: 'Slide ${i + 1}',
        ),
      );
    }
    return Presentation(
      version: 'fast_reorder_demo',
      title: 'Demo',
      directory: _dir.path,
      slides: List.unmodifiable(slides),
    );
  }

  @override
  Future<Slide> createBlankSlide(
    String directory, {
    required String fileName,
    String title = 'Slide em branco',
  }) async {
    final targetDir = directory.isEmpty ? _dir.path : directory;
    final file = File('$targetDir${Platform.pathSeparator}$fileName')
      ..writeAsBytesSync(_png1x1);
    return Slide(
      fileName: fileName,
      path: file.path,
      width: 1920,
      height: 1080,
      title: title,
    );
  }
}

class _FakeClipboard implements ClipboardImageService {
  _FakeClipboard(this.bytes);
  Uint8List? bytes;

  @override
  Future<Uint8List?> readImageBytes() async => bytes;
}

Future<Presentation> _createTempDeck(Directory dir, {int count = 3}) async {
  final png = _png1x1;
  final slides = <Slide>[];
  for (var i = 0; i < count; i++) {
    final fileName = 's$i.png';
    final file = File('${dir.path}${Platform.pathSeparator}$fileName');
    await file.writeAsBytes(png);
    slides.add(
      Slide(
        fileName: fileName,
        path: file.path,
        width: 1600,
        height: 900,
        title: 'Slide ${i + 1}',
      ),
    );
  }
  return Presentation(
    version: 'deck_reorder_${dir.path.hashCode}',
    title: 'Deck de Teste',
    directory: dir.path,
    slides: List.unmodifiable(slides),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ReorderPanel drag-and-drop, arrow buttons, hide and insert blank', () {
    testWidgets(
      'reorders via drag-and-drop and arrow buttons, toggles hidden badge, and inserts blank slide',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final dir = Directory.systemTemp.createTempSync('lp_reorder_ui_');
        addTearDown(() => dir.deleteSync(recursive: true));
        final importer = _FastReorderImporter(dir);
        final repo = PresentationRepositoryImpl(importer);
        addTearDown(repo.close);

        await repo.loadDemo((_) {}, presentLocally: true);
        expect(repo.snapshot.presentation!.slides.length, 4);

        Future<void> pumpPanel() => tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ListenableBuilder(
                listenable: repo,
                builder: (context, _) => ReorderPanel(
                  deck: repo.snapshot.presentation!,
                  onBack: () {},
                  onReorder: repo.reorder,
                  onToggleHidden: repo.toggleSlideHidden,
                  onInsertBlank: repo.insertBlankSlide,
                ),
              ),
            ),
          ),
        );

        await pumpPanel();
        await tester.pumpAndSettle();

        final initialTitles = [
          for (final s in repo.snapshot.presentation!.slides) s.title,
        ];

        // Reorder via arrow button: move slide 1 later -> swaps index 0 and 1.
        await tester.tap(find.byTooltip('Mover slide 1 para depois'));
        await tester.pumpAndSettle();
        expect(repo.snapshot.presentation!.slides[0].title, initialTitles[1]);
        expect(repo.snapshot.presentation!.slides[1].title, initialTitles[0]);

        // Reorder via drag-and-drop: drag card 0 onto card 2.
        final dragStart = tester.getCenter(
          find.text('1  ${initialTitles[1]}'),
        );
        final dragEnd = tester.getCenter(find.text('3  ${initialTitles[2]}'));
        await tester.dragFrom(dragStart, dragEnd - dragStart);
        await tester.pumpAndSettle();
        expect(repo.snapshot.presentation!.slides[2].title, initialTitles[1]);

        // Toggle hidden on slide 1 -> 'Oculto' badge appears.
        await tester.tap(find.byTooltip('Ocultar slide').first);
        await tester.pumpAndSettle();
        expect(repo.snapshot.presentation!.slides[0].hidden, isTrue);
        expect(find.text('Oculto'), findsOneWidget);

        // Insert blank slide after slide 1 -> slide count increases to 5.
        await tester.tap(
          find.byTooltip('Inserir slide em branco após este').first,
        );
        await tester.pumpAndSettle();
        expect(repo.snapshot.presentation!.slides.length, 5);
        expect(
          repo.snapshot.presentation!.slides[1].title,
          'Slide em branco',
        );
        expect(
          File(repo.snapshot.presentation!.slides[1].path).existsSync(),
          isTrue,
        );

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });

  group('Hidden slides skipping and protection', () {
    test(
      'skips hidden slides in nextPosition, previousPosition, audienceSteps, preloadPositions, and prevents hiding last visible slide',
      () async {
        final dir = await Directory.systemTemp.createTemp('lp_hidden_');
        addTearDown(() => dir.delete(recursive: true));
        final deck = await _createTempDeck(dir, count: 4);
        final importer = SlideImportService(directoryProvider: () async => dir);
        final repo = PresentationRepositoryImpl(importer);
        addTearDown(repo.close);

        // Inject deck via custom import override or direct start? Use importer subclass.
        final customRepo = PresentationRepositoryImpl(
          _FixedDeckImporter(dir, deck),
        );
        addTearDown(customRepo.close);

        await customRepo.importFiles(['dummy.png'], (_) {}, presentLocally: true);

        // Hide slide index 1 and 2; keep 0 and 3 visible.
        customRepo.toggleSlideHidden(1);
        customRepo.toggleSlideHidden(2);
        expect(customRepo.snapshot.presentation!.slides[1].hidden, isTrue);
        expect(customRepo.snapshot.presentation!.slides[2].hidden, isTrue);

        // Hide slide 0 -> only slide 3 remains visible.
        customRepo.toggleSlideHidden(0);
        expect(customRepo.snapshot.presentation!.slides[0].hidden, isTrue);
        // Active slide automatically moved to first remaining visible slide (3).
        expect(customRepo.snapshot.slideIndex, 3);

        // Attempt to hide the last visible slide (3) -> must be prevented!
        customRepo.toggleSlideHidden(3);
        expect(customRepo.snapshot.presentation!.slides[3].hidden, isFalse);

        // Un-hide slide 0 so visible slides are 0 and 3 (1 and 2 remain hidden).
        customRepo.toggleSlideHidden(0);
        expect(customRepo.snapshot.presentation!.slides[0].hidden, isFalse);

        // Start presenting: starts on first visible slide (0).
        customRepo.start();
        customRepo.setNavigation(AudienceNavigation.free);
        expect(customRepo.snapshot.slideIndex, 0);
        expect(customRepo.snapshot.nextPosition, (slideIndex: 3, stepIndex: 0));
        expect(
          AudienceSnapshotMessage.preloadPositions(customRepo.audienceSnapshot),
          [(slideIndex: 3, stepIndex: 0)],
        );
        expect(customRepo.audienceSnapshot.audienceSteps(0), [0]);
        expect(customRepo.audienceSnapshot.audienceSteps(1), isEmpty);
        expect(customRepo.audienceSnapshot.audienceSteps(2), isEmpty);
        expect(customRepo.audienceSnapshot.audienceSteps(3), [0]);

        // Advance -> jumps directly from 0 to 3.
        customRepo.next();
        expect(customRepo.snapshot.slideIndex, 3);
        expect(
          customRepo.snapshot.previousPosition,
          (slideIndex: 0, stepIndex: 0),
        );
        customRepo.previous();
        expect(customRepo.snapshot.slideIndex, 0);
      },
    );
  });

  group('insertBlankSlide and pasteClipboardImage', () {
    test(
      'insertBlankSlide works on local deck and pasteClipboardImage adapts to whiteboard vs live slide',
      () async {
        final dir = await Directory.systemTemp.createTemp('lp_paste_');
        addTearDown(() => dir.delete(recursive: true));
        final png = _png1x1;
        final clipboard = _FakeClipboard(png);
        final importer = SlideImportService(directoryProvider: () async => dir);
        final repo = PresentationRepositoryImpl(importer);
        final host = fakes.WindowHost();
        final sharing = fakes.Sharing();
        final vm = PresenterViewModel(
          repo,
          sharing,
          ProjectionRepositoryImpl(repo, host),
          clipboardImageService: clipboard,
        );
        addTearDown(() async {
          await vm.shutdown();
          host.dispose();
          sharing.dispose();
        });

        await vm.demo();
        vm.showPanel(PresenterPanel.reorder);
        final beforeBlank = vm.presentation!.slides.length;
        await vm.insertBlankSlide(0);
        expect(vm.presentation!.slides.length, beforeBlank + 1);
        expect(vm.presentation!.slides[1].title, 'Slide em branco');

        // Start presenting, then paste clipboard image while on whiteboard -> sets whiteboardImage.
        vm.closeReorder();
        await vm.openForAudience();
        vm.closeSharingPanel();
        expect(vm.snapshot.status, PresentationStatus.presenting);

        vm.toggleWhiteboard();
        expect(vm.snapshot.isWhiteboard, isTrue);
        await vm.pasteClipboardImage();
        expect(vm.snapshot.whiteboardImage, isNotNull);
        expect(await File(vm.snapshot.whiteboardImage!.path).exists(), isTrue);

        // Return to slide 1 and paste clipboard image EVEN WHILE PRESENTING -> inserts temporary slide right after current slide and selects it.
        vm.toggleWhiteboard();
        expect(vm.snapshot.isWhiteboard, isFalse);
        vm.selectSlide(1);
        final beforePasteCount = vm.presentation!.slides.length;
        await vm.pasteClipboardImage();
        expect(vm.presentation!.slides.length, beforePasteCount + 1);
        expect(vm.snapshot.slideIndex, 2);
        expect(vm.presentation!.slides[2].title, 'Recorte colado');
        expect(await File(vm.presentation!.slides[2].path).exists(), isTrue);
        expect(repo.audienceSnapshot.slideIndex, 2);

        // Empty clipboard surfaces user-friendly error.
        clipboard.bytes = null;
        await vm.pasteClipboardImage();
        expect(
          vm.error,
          'Nenhuma imagem encontrada na área de transferência.',
        );
      },
    );
  });
}

class _FixedDeckImporter extends SlideImportService {
  _FixedDeckImporter(Directory dir, this._deck)
    : super(directoryProvider: () async => dir);

  final Presentation _deck;

  @override
  Future<Presentation> importFiles(
    List<String> paths,
    void Function(ImportProgress) progress, {
    PptxImportMode mode = PptxImportMode.preserveSteps,
  }) async =>
      _deck;
}

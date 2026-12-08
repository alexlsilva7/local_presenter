import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/core/ui/app_theme.dart';
import 'package:local_presenter/data/repositories/viewer/viewer_repository.dart';
import 'package:local_presenter/domain/entities/audience_navigation.dart';
import 'package:local_presenter/domain/entities/classroom_tools.dart';
import 'package:local_presenter/domain/entities/laser.dart';
import 'package:local_presenter/domain/entities/slide_annotation.dart';
import 'package:local_presenter/domain/entities/viewer_snapshot.dart';
import 'package:local_presenter/ui/viewer/viewer_view_model.dart';
import 'package:local_presenter/ui/viewer/widgets/viewer_slide.dart';
import 'package:local_presenter/ui/viewer/widgets/viewer_slide_area.dart';
import 'package:local_presenter/ui/viewer/widgets/viewer_slide_picker.dart';

class _FakeViewerRepository extends ChangeNotifier implements ViewerRepository {
  _FakeViewerRepository(this.snapshot);

  @override
  ViewerSnapshot? snapshot;

  @override
  final ValueNotifier<LaserMark?> laser = ValueNotifier(null);

  @override
  final ValueNotifier<Map<String, List<SlideAnnotation>>> annotations =
      ValueNotifier(const {});

  @override
  final ValueNotifier<ClassroomSnapshot> classroom = ValueNotifier(
    ClassroomSnapshot.empty,
  );

  @override
  bool connected = true;

  @override
  Future<void> connect() async {}

  @override
  void votePoll({
    required String pollId,
    required int optionIndex,
    required String voterId,
  }) {}

  @override
  void submitQuestion({
    required String text,
    String authorName = '',
    required String studentId,
    int? slideNumber,
  }) {}

  @override
  void toggleQuestionUpvote({
    required String questionId,
    required String studentId,
  }) {}

  @override
  void setHandRaised({
    required bool raised,
    String name = '',
    required String studentId,
  }) {}

  @override
  void dispose() {
    laser.dispose();
    annotations.dispose();
    classroom.dispose();
    super.dispose();
  }
}

void main() {
  testWidgets('compact touch zoom pill resets and expires', (tester) async {
    final laser = ValueNotifier<LaserMark?>(null);
    addTearDown(laser.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ViewerSlideArea(
            snapshot: const ViewerSnapshot(
              instance: 'presenter',
              revision: 0,
              status: 'presenting',
              isBlack: false,
              isWhiteboard: true,
              slideIndex: 0,
              title: 'Aula',
              version: 'deck',
              slides: [
                ViewerSlide(
                  url: 'http://127.0.0.1/slides/deck/slide.png',
                  title: 'Slide',
                  width: 800,
                  height: 400,
                ),
              ],
            ),
            laser: laser,
            fullscreen: false,
            showZoomMenu: false,
            onFullscreen: () {},
          ),
        ),
      ),
    );
    final center = tester.getCenter(find.byType(ViewerSlideImage));
    Future<void> doubleTap() async {
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(center);
      await tester.pump();
    }

    await doubleTap();
    expect(find.text('200% · Ajustar'), findsOneWidget);
    await tester.tap(find.text('200% · Ajustar'));
    await tester.pump();
    expect(find.text('200% · Ajustar'), findsNothing);
    await doubleTap();
    expect(find.text('200% · Ajustar'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('200% · Ajustar'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'viewer pans by drag and keyboard with large text on a narrow screen',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 600);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final laser = ValueNotifier<LaserMark?>(null);
      addTearDown(laser.dispose);
      var advances = 0;
      var returns = 0;
      var fullscreenToggles = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(dark: true),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: ViewerSlideArea(
              snapshot: const ViewerSnapshot(
                instance: 'presenter',
                revision: 0,
                status: 'presenting',
                isBlack: false,
                slideIndex: 0,
                title: 'Aula',
                version: 'deck',
                slides: [
                  ViewerSlide(
                    url: 'http://127.0.0.1/slides/deck/slide.png',
                    title: 'Gráfico',
                    width: 800,
                    height: 400,
                  ),
                ],
              ),
              laser: laser,
              fullscreen: false,
              onFullscreen: () => fullscreenToggles++,
              onChooseSlide: () {},
              onNext: () => advances++,
              onPrevious: () => returns++,
              onFollowLive: () {},
              presenterPosition: 'Professor no slide 1',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final slide = find.byType(ViewerSlideImage);
      final fit = tester.getRect(slide);
      final rightEdge = fit.topRight + const Offset(-12, 12);
      final leftEdge = fit.bottomLeft + const Offset(12, -12);
      final zoomMenu = find.byTooltip('Zoom do slide (+/−/0)');
      expect(tester.getSize(zoomMenu).shortestSide, greaterThanOrEqualTo(44));
      await tester.tap(zoomMenu);
      await tester.pumpAndSettle();
      final reduce = tester.widget<PopupMenuItem<VoidCallback>>(
        find.widgetWithText(PopupMenuItem<VoidCallback>, 'Reduzir'),
      );
      expect(reduce.enabled, isFalse);
      await tester.tap(find.text('Ampliar'));
      await tester.pumpAndSettle();
      expect(tester.getRect(slide).width, closeTo(fit.width * 1.25, .01));
      await tester.tap(zoomMenu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reduzir'));
      await tester.pumpAndSettle();
      expect(tester.getRect(slide), fit);
      await tester.tap(zoomMenu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ampliar'));
      await tester.pumpAndSettle();
      await tester.tap(zoomMenu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajustar à tela'));
      await tester.pumpAndSettle();
      expect(tester.getRect(slide), fit);

      await tester.dragFrom(fit.center, const Offset(-100, 4));
      await tester.dragFrom(fit.center, const Offset(100, 4));
      await tester.dragFrom(fit.center, const Offset(2, 100));
      expect(advances, 1);
      expect(returns, 1);

      // Edge taps fire immediately without waiting for kDoubleTapTimeout.
      await tester.tapAt(rightEdge, kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect(advances, 2);
      await tester.tapAt(leftEdge);
      await tester.pump();
      expect(returns, 2);
      await tester.tapAt(fit.center);
      await tester.pump(kDoubleTapTimeout);
      await tester.tapAt(fit.topRight + const Offset(-12, -12));
      await tester.pump();
      expect(advances, 2);
      expect(returns, 2);

      // Double-tap on slide center zooms to 2x near tap without fullscreen,
      // and a second double-tap resets to fit.
      final tapTarget = fit.center + const Offset(40, -50);
      await tester.tapAt(tapTarget);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(tapTarget);
      await tester.pumpAndSettle();
      final doubleTapped = tester.getRect(slide);
      expect(doubleTapped.width, closeTo(fit.width * 2, .01));
      expect(doubleTapped.center.dx, lessThan(fit.center.dx));
      expect(fullscreenToggles, 0);

      await tester.tapAt(tapTarget);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(tapTarget);
      await tester.pumpAndSettle();
      expect(tester.getRect(slide), fit);
      expect(fullscreenToggles, 0);

      // Tapping the fullscreen button triggers onFullscreen.
      await tester.tap(find.byTooltip('Ver em tela cheia (F)'));
      await tester.pump();
      expect(fullscreenToggles, 1);

      Focus.of(tester.element(slide)).requestFocus();
      await tester.pump();
      for (var i = 0; i < 2; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.equal);
        await tester.pumpAndSettle();
      }
      final magnified = tester.getRect(slide);
      expect(magnified.width, closeTo(fit.width * 1.5, .01));

      await tester.dragFrom(magnified.center, const Offset(-145, 0));
      await tester.pumpAndSettle();
      final panned = tester.getRect(slide);
      expect(panned.left, lessThan(magnified.left));
      expect(panned.right, closeTo(fit.right, .01));
      await tester.tapAt(rightEdge);
      await tester.pump(kDoubleTapTimeout);
      expect(advances, 2);

      Focus.of(tester.element(slide)).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(tester.getRect(slide).left, greaterThan(panned.left));

      await tester.sendKeyEvent(LogicalKeyboardKey.minus);
      await tester.pumpAndSettle();
      expect(tester.getRect(slide).width, closeTo(fit.width * 1.25, .01));
      await tester.sendKeyEvent(LogicalKeyboardKey.digit0);
      await tester.pumpAndSettle();
      expect(tester.getRect(slide), fit);

      for (var i = 0; i < 8; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final focused = FocusManager.instance.primaryFocus?.context;
        if (focused
                ?.findAncestorWidgetOfExactType<
                  PopupMenuButton<VoidCallback>
                >() !=
            null) {
          break;
        }
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Ampliar'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Ampliar'), findsNothing);

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ViewerSlidePicker renders thumbnail grid, filters, highlights selection, and returns tapped index',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(900, 700);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const url1 = 'http://127.0.0.1/slides/deck/1.png';
      const url2 = 'http://127.0.0.1/slides/deck/2.png';
      const url3 = 'http://127.0.0.1/slides/deck/3.png';

      final completer1 = Completer<ImageInfo>();
      final cache = PaintingBinding.instance.imageCache;
      cache.clear();
      cache.putIfAbsent(
        ResizeImage.resizeIfNeeded(
          320,
          null,
          const NetworkImage('$url1?thumb=1'),
        ),
        () => OneFrameImageStreamCompleter(completer1.future),
      );
      addTearDown(cache.clear);

      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(Colors.blue, BlendMode.src);
      final picture = recorder.endRecording();
      final decoded = await picture.toImage(10, 10);
      picture.dispose();
      addTearDown(decoded.dispose);

      final repo = _FakeViewerRepository(
        const ViewerSnapshot(
          instance: 'presenter',
          revision: 1,
          status: 'presenting',
          isBlack: false,
          slideIndex: 1,
          title: 'Aula',
          version: 'deck',
          navigation: AudienceNavigation.free,
          slides: [
            ViewerSlide(
              url: url1,
              title: 'Introdução',
              width: 800,
              height: 600,
            ),
            ViewerSlide(
              url: url2,
              title: 'Desenvolvimento',
              width: 800,
              height: 600,
            ),
            ViewerSlide(url: url3, title: 'Conclusão', width: 800, height: 600),
          ],
        ),
      );
      final vm = ViewerViewModel(repo);
      addTearDown(vm.dispose);
      addTearDown(repo.dispose);

      int? picked;
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(dark: true),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  picked = await showDialog<int>(
                    context: context,
                    builder: (_) => ViewerSlidePicker(viewModel: vm),
                  );
                },
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir'));
      await tester.pump();
      completer1.complete(ImageInfo(image: decoded.clone()));
      await tester.pumpAndSettle();

      final grid = tester.widget<GridView>(find.byType(GridView));
      final delegate =
          grid.gridDelegate as SliverGridDelegateWithMaxCrossAxisExtent;
      expect(delegate.maxCrossAxisExtent, 200);
      expect(delegate.crossAxisSpacing, 10);
      expect(delegate.mainAxisSpacing, 10);
      expect(delegate.childAspectRatio, 1.18);

      final thumbUrls = tester.widgetList<Image>(find.byType(Image)).map((img) {
        final provider = img.image;
        if (provider is ResizeImage) {
          return (provider.imageProvider as NetworkImage).url;
        }
        return (provider as NetworkImage).url;
      }).toList();
      expect(thumbUrls, ['$url1?thumb=1', '$url2?thumb=1', '$url3?thumb=1']);

      final selectedSemantics = tester.getSemantics(
        find.bySemanticsLabel('2. Desenvolvimento'),
      );
      expect(selectedSemantics.flagsCollection.isButton, isTrue);
      expect(selectedSemantics.flagsCollection.isSelected, ui.Tristate.isTrue);

      final unselectedSemantics = tester.getSemantics(
        find.bySemanticsLabel('1. Introdução'),
      );
      expect(unselectedSemantics.flagsCollection.isButton, isTrue);
      expect(
        unselectedSemantics.flagsCollection.isSelected,
        ui.Tristate.isFalse,
      );

      // Filter by title, then by number, then tap to pop index.
      await tester.enterText(
        find.widgetWithText(TextField, 'Número ou título'),
        'conclus',
      );
      await tester.pumpAndSettle();
      expect(find.text('3. Conclusão'), findsOneWidget);
      expect(find.text('1. Introdução'), findsNothing);
      expect(find.text('2. Desenvolvimento'), findsNothing);

      await tester.enterText(
        find.widgetWithText(TextField, 'Número ou título'),
        '99',
      );
      await tester.pumpAndSettle();
      expect(find.text('Nenhum slide encontrado.'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Número ou título'),
        '3',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('3. Conclusão'));
      await tester.pumpAndSettle();
      expect(picked, 2);

      expect(tester.takeException(), isNull);
    },
  );
}

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/data/repositories/presentation/classroom_tools.dart';
import 'package:local_presenter/data/repositories/presentation/presentation_repository_impl.dart';
import 'package:local_presenter/data/repositories/projection/projection_repository_impl.dart';
import 'package:local_presenter/data/services/clipboard/clipboard_image_service.dart';
import 'package:local_presenter/data/services/import/slide_import_service.dart';
import 'package:local_presenter/data/services/server/audience_snapshot_message.dart';
import 'package:local_presenter/data/services/viewer/audience_snapshot_decoder.dart';
import 'package:local_presenter/domain/entities/classroom_tools.dart';
import 'package:local_presenter/domain/entities/presentation.dart';
import 'package:local_presenter/domain/entities/projection.dart';
import 'package:local_presenter/domain/entities/slide_annotation.dart';
import 'package:local_presenter/ui/presenter/presenter_view.dart';
import 'package:local_presenter/ui/presenter/presenter_view_model.dart';
import 'package:local_presenter/ui/presenter/widgets/annotation_toolbar.dart';
import 'package:local_presenter/ui/presenter/widgets/classroom_tools_panel.dart';
import 'package:local_presenter/ui/presenter/widgets/import_panel.dart';
import 'package:local_presenter/ui/presenter/widgets/presenter_annotation_surface.dart';
import 'package:local_presenter/ui/viewer/widgets/viewer_poll_overlay.dart';
import 'package:local_presenter/ui/widgets/laser_overlay.dart';
import 'package:local_presenter/ui/widgets/whiteboard.dart';

import 'projection_test.dart' as fakes;

final Uint8List _png1x1 = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

class _FakeClipboard implements ClipboardImageService {
  _FakeClipboard(this.bytes);
  final Uint8List? bytes;

  @override
  Future<Uint8List?> readImageBytes() async => bytes;
}

class _FastDeckImporter extends SlideImportService {
  _FastDeckImporter(this._dir) : super(directoryProvider: () async => _dir);
  final Directory _dir;

  @override
  Future<Presentation> demo(void Function(ImportProgress) progress) async {
    final slides = <Slide>[];
    for (var i = 0; i < 2; i++) {
      final name = 'slide_$i.png';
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
      version: 'wave_b_demo',
      title: 'Aula Wave B',
      directory: _dir.path,
      slides: List.unmodifiable(slides),
    );
  }

  @override
  Future<Slide> saveImageBytes(
    String directory,
    Uint8List bytes, {
    required String fileName,
    String title = 'Recorte colado',
  }) async {
    final targetDir = directory.isEmpty ? _dir.path : directory;
    final file = File('$targetDir${Platform.pathSeparator}$fileName')
      ..writeAsBytesSync(bytes);
    return Slide(
      fileName: fileName,
      path: file.path,
      width: 800,
      height: 450,
      title: title,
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

  @override
  Future<void> close() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('1. Whiteboard pasted image drag, zoom, reset and sync', () {
    testWidgets(
      'dragging pasted image via PresenterAnnotationSurface updates placement, toolbar zoom/reset works, and placement syncs to LAN and Projection',
      (tester) async {
        final dir = Directory.systemTemp.createTempSync('lp_wb_drag_');
        addTearDown(() => dir.deleteSync(recursive: true));
        final repo = PresentationRepositoryImpl(_FastDeckImporter(dir));
        final host = fakes.WindowHost();
        final sharing = fakes.Sharing();
        final vm = PresenterViewModel(
          repo,
          sharing,
          ProjectionRepositoryImpl(repo, host),
          clipboardImageService: _FakeClipboard(_png1x1),
        );

        await vm.demo();
        await vm.openForAudience();
        vm.closeSharingPanel();
        vm.toggleWhiteboard();
        await vm.pasteClipboardImage();
        vm.selectAnnotationTool(AnnotationTool.cursor);

        expect(vm.whiteboardImagePlacement, const WhiteboardImagePlacement());

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  SizedBox(
                    width: 800,
                    height: 450,
                    child: ListenableBuilder(
                      listenable: vm,
                      builder: (context, _) => PresenterAnnotationSurface(
                        viewModel: vm,
                        slideSize: whiteboardSize,
                        revision: vm.snapshot.revision,
                        tool: vm.annotationTool,
                        child: Whiteboard(
                          background: vm.snapshot.whiteboardBackground,
                          backgroundImagePlacement: vm.whiteboardImagePlacement,
                          backgroundImage: const ColoredBox(color: Colors.teal),
                        ),
                      ),
                    ),
                  ),
                  AnnotationToolbar(viewModel: vm),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Drag the pasted image from center by (+80, -45) inside 800x450 -> dx=+0.1, dy=-0.1.
        final center = tester.getCenter(find.byType(Whiteboard));
        await tester.dragFrom(center, const Offset(80, -45));
        await tester.pumpAndSettle();

        expect(vm.whiteboardImagePlacement.x, closeTo(0.6, 0.03));
        expect(vm.whiteboardImagePlacement.y, closeTo(0.4, 0.03));

        // Zoom out, zoom in, and reset via toolbar buttons.
        final initialScale = vm.whiteboardImagePlacement.scale;
        await tester.tap(find.byTooltip(RegExp('^Reduzir imagem')));
        await tester.pumpAndSettle();
        expect(vm.whiteboardImagePlacement.scale, lessThan(initialScale));

        await tester.tap(find.byTooltip(RegExp('^Ampliar imagem')));
        await tester.pumpAndSettle();
        expect(vm.whiteboardImagePlacement.scale, closeTo(initialScale, 0.001));

        // Verify sync over AudienceSnapshotMessage -> AudienceSnapshotDecoder and ProjectionSnapshot.
        final snap = repo.audienceSnapshot;
        final wire = jsonDecode(
          jsonEncode(AudienceSnapshotMessage.encode(snap)),
        ) as Map<String, dynamic>;
        final decoded = AudienceSnapshotDecoder.decode(wire);
        expect(decoded.whiteboardImagePlacement, snap.whiteboardImagePlacement);

        final projection = ProjectionSnapshot.fromJson(
          ProjectionSnapshot.fromPresentation(snap).toJson(),
        );
        expect(
          projection.whiteboardImagePlacement,
          snap.whiteboardImagePlacement,
        );

        // Reset placement button returns to default center/scale.
        await tester.tap(find.byTooltip(RegExp('^Centralizar imagem')));
        await tester.pumpAndSettle();
        expect(vm.whiteboardImagePlacement, const WhiteboardImagePlacement());

        await tester.pumpWidget(const SizedBox.shrink());
        await vm.shutdown();
        host.dispose();
        sharing.dispose();
      },
    );
  });

  testWidgets('whiteboard text size can be set before and after typing', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('lp_wb_text_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final repo = PresentationRepositoryImpl(_FastDeckImporter(dir));
    final host = fakes.WindowHost();
    final sharing = fakes.Sharing();
    final vm = PresenterViewModel(
      repo,
      sharing,
      ProjectionRepositoryImpl(repo, host),
    );
    await vm.demo();
    await vm.openForAudience();
    vm.closeSharingPanel();
    vm.toggleWhiteboard();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              SizedBox(
                width: 640,
                height: 360,
                child: ListenableBuilder(
                  listenable: vm,
                  builder: (_, _) => PresenterAnnotationSurface(
                    viewModel: vm,
                    slideSize: whiteboardSize,
                    revision: vm.snapshot.revision,
                    tool: vm.annotationTool,
                    child: const Whiteboard(),
                  ),
                ),
              ),
              AnnotationToolbar(viewModel: vm),
            ],
          ),
        ),
      ),
    );

    Future<void> chooseSize(String name) async {
      await tester.tap(find.byTooltip(RegExp('^Tamanho do texto')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(CheckedPopupMenuItem<AnnotationTextSize>, name),
      );
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byTooltip('Texto · T'));
    await tester.pumpAndSettle();
    await chooseSize('Grande');
    final origin = tester.getTopLeft(find.byType(Whiteboard));
    final anchor = origin + const Offset(100, 100);
    await tester.tapAt(anchor);
    await tester.pumpAndSettle();
    final editor = find.byType(TextField);
    expect(
      tester.widget<TextField>(editor).style!.fontSize,
      closeTo(30.24, .01),
    );
    await tester.enterText(editor, 'Exemplo');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(vm.committedAnnotations.single.textSize, AnnotationTextSize.large);

    await tester.tap(find.byTooltip('Cursor · V'));
    await tester.pumpAndSettle();
    await tester.tapAt(anchor + const Offset(4, 4));
    await tester.pumpAndSettle();
    await chooseSize('Pequeno');
    final mark = vm.committedAnnotations.single;
    expect(mark.text, 'Exemplo');
    expect(mark.textSize, AnnotationTextSize.small);

    final snapshot = repo.audienceSnapshot;
    final decoded = annotationsFromJson(
      jsonDecode(jsonEncode([mark.toJson()])),
    );
    expect(decoded.single.textSize, AnnotationTextSize.small);
    final projection = ProjectionSnapshot.fromJson(
      ProjectionSnapshot.fromPresentation(
        snapshot,
        annotations: [mark],
      ).toJson(),
    );
    expect(projection.annotations.single.textSize, AnnotationTextSize.small);
    vm.undoAnnotation();
    expect(vm.committedAnnotations.single.textSize, AnnotationTextSize.large);
    vm.redoAnnotation();
    expect(vm.committedAnnotations.single.textSize, AnnotationTextSize.small);

    await tester.pumpWidget(const SizedBox.shrink());
    await vm.shutdown();
    host.dispose();
    sharing.dispose();
  });

  group('2. Removable pasted and blank slides', () {
    testWidgets(
      'removeSlide works in local and presenting modes, refuses non-removable or last visible slide, and shows delete buttons in LivePanel & ReorderPanel',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 960);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final dir = Directory.systemTemp.createTempSync('lp_remove_slide_');
        addTearDown(() => dir.deleteSync(recursive: true));
        final repo = PresentationRepositoryImpl(_FastDeckImporter(dir));
        final host = fakes.WindowHost();
        final sharing = fakes.Sharing();
        final vm = PresenterViewModel(
          repo,
          sharing,
          ProjectionRepositoryImpl(repo, host),
          clipboardImageService: _FakeClipboard(_png1x1),
        );

        await vm.demo();
        expect(vm.presentation!.slides.length, 2);
        expect(vm.presentation!.slides.every((s) => !s.removable), isTrue);

        // Non-removable slide cannot be removed.
        vm.removeSlide(0);
        expect(vm.presentation!.slides.length, 2);

        // Insert blank slide in reorder panel -> removable == true, delete button visible.
        vm.openReorder();
        await vm.insertBlankSlide(0);
        expect(vm.presentation!.slides.length, 3);
        expect(vm.presentation!.slides[1].removable, isTrue);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ListenableBuilder(
                listenable: vm,
                builder: (context, _) => ReorderPanel(
                  deck: vm.presentation!,
                  onBack: vm.closeReorder,
                  onReorder: vm.reorder,
                  onToggleHidden: vm.toggleSlideHidden,
                  onInsertBlank: vm.insertBlankSlide,
                  onRemoveSlide: vm.removeSlide,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final reorderDelete = find.byTooltip('Remover slide temporário');
        expect(reorderDelete, findsOneWidget);
        await tester.tap(reorderDelete);
        await tester.pumpAndSettle();
        expect(vm.presentation!.slides.length, 2);

        // If all non-removable slides are hidden and only 1 removable slide is visible, removal is refused.
        await vm.insertBlankSlide(0);
        expect(vm.presentation!.slides.length, 3);
        vm.toggleSlideHidden(0);
        vm.toggleSlideHidden(2);
        // Only index 1 (removable blank) is visible -> removing it must be refused.
        vm.removeSlide(1);
        expect(vm.presentation!.slides.length, 3);
        // Restore visibility & remove blank slide.
        vm.toggleSlideHidden(0);
        vm.toggleSlideHidden(2);
        vm.removeSlide(1);
        expect(vm.presentation!.slides.length, 2);

        // Switch to live presenting mode, paste clipboard image -> removable slide appears with delete button in LivePanel.
        vm.closeReorder();
        await vm.openForAudience();
        vm.closeSharingPanel();
        expect(vm.snapshot.status, PresentationStatus.presenting);

        vm.selectSlide(0);
        await vm.pasteClipboardImage();
        expect(vm.presentation!.slides.length, 3);
        expect(vm.snapshot.slideIndex, 1);
        expect(vm.presentation!.slides[1].removable, isTrue);
        expect(vm.canRemoveCurrentSlide, isTrue);

        await tester.pumpWidget(
          MaterialApp(home: PresenterView(viewModel: vm)),
        );
        await tester.pumpAndSettle();

        final liveDeleteButtons = find.byTooltip('Remover slide colado');
        expect(liveDeleteButtons, findsAtLeastNWidgets(1));
        await tester.tap(liveDeleteButtons.first);
        await tester.pumpAndSettle();

        expect(vm.presentation!.slides.length, 2);
        expect(vm.canRemoveCurrentSlide, isFalse);

        await tester.pumpWidget(const SizedBox.shrink());
        await vm.shutdown();
        host.dispose();
        sharing.dispose();
      },
    );
  });

  group(
    '3. Configurable polls (custom options, vote change, hidden results)',
    () {
      test('ClassroomTools.startPoll supports custom options, allowVoteChange, and showResultsToStudents', () {
        final tools = ClassroomTools();
        addTearDown(tools.dispose);

        tools.startPoll(
          PollPreset.custom,
          question: 'Qual linguagem prefere?',
          customOptions: const ['Dart', 'Rust', 'Go', 'Python', 'TypeScript'],
          allowVoteChange: true,
          showResultsToStudents: false,
          showResultsOnProjection: true,
        );

        final poll = tools.poll!;
        expect(poll.preset, PollPreset.custom);
        expect(poll.options, ['Dart', 'Rust', 'Go', 'Python', 'TypeScript']);
        expect(poll.allowVoteChange, isTrue);
        expect(poll.showResultsToStudents, isFalse);
        expect(poll.showResultsOnProjection, isTrue);

        // Initial vote for option 0.
        expect(
          tools.recordVote(pollId: poll.id, optionIndex: 0, voterId: 'alice'),
          isTrue,
        );
        expect(tools.poll!.counts, [1, 0, 0, 0, 0]);

        // Changing vote moves count cleanly from option 0 to option 3.
        expect(
          tools.recordVote(pollId: poll.id, optionIndex: 3, voterId: 'alice'),
          isTrue,
        );
        expect(tools.poll!.counts, [0, 0, 0, 1, 0]);

        // Toggle student results visibility.
        tools.togglePollShowResultsToStudents();
        expect(tools.poll!.showResultsToStudents, isTrue);
      });

      testWidgets(
        'ViewerPollOverlay hides results until released/closed and supports vote change when allowVoteChange is true',
        (tester) async {
          var voted = 0;
          final hiddenPoll = const QuickPoll(
            id: 'p1',
            preset: PollPreset.custom,
            question: 'Melhor horário?',
            options: ['Manhã', 'Tarde', 'Noite'],
            counts: [2, 1, 0],
            isOpen: true,
            showResultsOnProjection: false,
            allowVoteChange: true,
            showResultsToStudents: false,
          );

          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: ViewerPollOverlay(
                  poll: hiddenPoll,
                  votedOptionIndex: 0,
                  onVote: (index) => voted = index,
                ),
              ),
            ),
          );

          expect(
            find.text(
              'Voto registrado · Aguardando o professor liberar os resultados.',
            ),
            findsOneWidget,
          );
          expect(
            find.text('Toque em outra opção para alterar seu voto'),
            findsOneWidget,
          );
          expect(find.byType(LinearProgressIndicator), findsNothing);

          // Tapping another option changes vote.
          await tester.tap(find.text('Tarde'));
          await tester.pump();
          expect(voted, 1);

          // Once results are released, progress bars appear.
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: ViewerPollOverlay(
                  poll: hiddenPoll.copyWith(showResultsToStudents: true),
                  votedOptionIndex: 1,
                  onVote: (index) => voted = index,
                ),
              ),
            ),
          );
          expect(find.byType(LinearProgressIndicator), findsNWidgets(3));
        },
      );

      testWidgets(
        'live poll bars retarget in place and respect reduced motion',
        (tester) async {
          const poll = QuickPoll(
            id: 'live',
            preset: PollPreset.yesNo,
            question: 'Sim ou não?',
            options: ['Sim', 'Não'],
            counts: [0, 0],
            isOpen: true,
            showResultsOnProjection: true,
          );

          Future<void> show(QuickPoll data, {bool reducedMotion = false}) =>
              tester.pumpWidget(
                MaterialApp(
                  home: MediaQuery(
                    data: MediaQueryData(disableAnimations: reducedMotion),
                    child: Scaffold(
                      body: ViewerPollOverlay(
                        poll: data,
                        votedOptionIndex: 0,
                        onVote: (_) {},
                      ),
                    ),
                  ),
                ),
              );
          double firstBar() => tester
              .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator).first,
              )
              .value!;

          await show(poll);
          await tester.pumpAndSettle();
          await show(poll.copyWith(counts: [1, 0]));
          expect(find.text('100% (1)'), findsOneWidget);
          await tester.pump(const Duration(milliseconds: 60));
          final inFlight = firstBar();
          expect(inFlight, allOf(greaterThan(0), lessThan(1)));

          await show(poll.copyWith(counts: [0, 1]));
          expect(firstBar(), closeTo(inFlight, 0.001));
          await tester.pumpAndSettle();
          expect(firstBar(), 0);

          await show(poll.copyWith(counts: [1, 0]), reducedMotion: true);
          expect(firstBar(), 1);
        },
      );

      testWidgets(
        'QuickPollToolSection edits, adds, removes options and launches custom poll with switches',
        (tester) async {
          final tools = ClassroomTools();
          addTearDown(tools.dispose);

          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: SizedBox(
                    width: 440,
                    child: ListenableBuilder(
                      listenable: tools,
                      builder: (context, _) => QuickPollToolSection(
                        poll: tools.poll,
                        onStart: tools.startPoll,
                        onToggleStudentResults:
                            tools.togglePollShowResultsToStudents,
                        onClose: tools.closePoll,
                        onClear: tools.clearPoll,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );

          await tester.enterText(
            find.widgetWithText(TextField, 'Pergunta'),
            'Qual framework?',
          );
          await tester.enterText(
            find.widgetWithText(TextField, 'Opção 1'),
            'Flutter',
          );
          await tester.enterText(
            find.widgetWithText(TextField, 'Opção 2'),
            'React',
          );

          // Add two options and remove the last one so 3 options remain.
          await tester.tap(find.text('+ Adicionar opção'));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.widgetWithText(TextField, 'Opção 3'),
            'Vue',
          );
          await tester.tap(find.text('+ Adicionar opção'));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.widgetWithText(TextField, 'Opção 4'),
            'Remover',
          );
          await tester.tap(find.byTooltip('Remover opção').last);
          await tester.pumpAndSettle();

          // Enable vote change and disable student results.
          await tester.tap(find.text('Permitir que alunos troquem o voto'));
          await tester.tap(find.text('Mostrar resultados aos alunos'));
          await tester.pumpAndSettle();

          final startButton = find.text('Iniciar enquete');
          await tester.ensureVisible(startButton);
          await tester.pumpAndSettle();
          await tester.tap(startButton);
          await tester.pumpAndSettle();

          expect(tools.poll, isNotNull);
          expect(tools.poll!.preset, PollPreset.custom);
          expect(tools.poll!.question, 'Qual framework?');
          expect(tools.poll!.options, ['Flutter', 'React', 'Vue']);
          expect(tools.poll!.allowVoteChange, isTrue);
          expect(tools.poll!.showResultsToStudents, isFalse);
          expect(find.text('Troca de voto liberada'), findsOneWidget);
        },
      );
    },
  );

  group('4. Right-edge vertical AnnotationColorRail in edit mode', () {
    testWidgets(
      'LivePanel displays AnnotationColorRail on the right edge in edit mode and updates annotationColor on tap',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 960);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final dir = Directory.systemTemp.createTempSync('lp_color_rail_');
        addTearDown(() => dir.deleteSync(recursive: true));
        final repo = PresentationRepositoryImpl(_FastDeckImporter(dir));
        final host = fakes.WindowHost();
        final sharing = fakes.Sharing();
        final vm = PresenterViewModel(
          repo,
          sharing,
          ProjectionRepositoryImpl(repo, host),
        );

        await vm.demo();
        // Entering whiteboard opens edit/annotation mode automatically.
        vm.toggleWhiteboard();

        await tester.pumpWidget(
          MaterialApp(home: PresenterView(viewModel: vm)),
        );
        await tester.pumpAndSettle();

        final rail = find.byType(AnnotationColorRail);
        expect(rail, findsOneWidget);
        final surface = find.byType(PresenterAnnotationSurface);
        final laser = find.byType(LaserOverlay);
        expect(surface, findsOneWidget);
        expect(laser, findsOneWidget);
        final stage = tester
            .widgetList<Stack>(
              find.ancestor(of: surface, matching: find.byType(Stack)),
            )
            .firstWhere(
              (stack) => stack.children.any(
                (child) => child is Positioned && child.child is LaserOverlay,
              ),
            );
        final surfaceIndex = stage.children.indexWhere(
          (child) =>
              child is Positioned && child.child is PresenterAnnotationSurface,
        );
        final laserIndex = stage.children.indexWhere(
          (child) => child is Positioned && child.child is LaserOverlay,
        );
        expect(surfaceIndex, greaterThanOrEqualTo(0));
        expect(laserIndex, greaterThan(surfaceIndex));

        // Verify the rail is positioned on the right half of the stage.
        final railRect = tester.getRect(rail);
        final wbRect = tester.getRect(find.byType(Whiteboard));
        expect(railRect.center.dx, greaterThan(wbRect.center.dx));

        // Tap a color swatch on the rail and confirm PresenterViewModel updates.
        expect(vm.annotationColor, AnnotationColor.red);
        await tester.tap(
          find.descendant(of: rail, matching: find.byTooltip('Cor · Azul')),
        );
        await tester.pumpAndSettle();
        expect(vm.annotationColor, AnnotationColor.blue);

        await tester.pumpWidget(const SizedBox.shrink());
        await vm.shutdown();
        host.dispose();
        sharing.dispose();
      },
    );
  });
}

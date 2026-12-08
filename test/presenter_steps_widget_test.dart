import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/core/ui/app_theme.dart';
import 'package:local_presenter/data/repositories/presentation/classroom_tools.dart';
import 'package:local_presenter/data/repositories/presentation/presentation_repository_impl.dart';
import 'package:local_presenter/data/repositories/projection/projection_repository_impl.dart';
import 'package:local_presenter/domain/entities/pptx_import.dart';
import 'package:local_presenter/domain/entities/laser.dart';
import 'package:local_presenter/domain/entities/lesson_clock.dart';
import 'package:local_presenter/domain/entities/slide_annotation.dart';
import 'package:local_presenter/ui/presenter/widgets/presenter_annotation_surface.dart';
import 'package:local_presenter/domain/entities/audience_navigation.dart';
import 'package:local_presenter/domain/entities/presentation.dart';
import 'package:local_presenter/domain/entities/projection.dart';
import 'package:local_presenter/ui/presenter/presenter_view.dart';
import 'package:local_presenter/ui/presenter/presenter_view_model.dart';
import 'package:local_presenter/ui/presenter/widgets/presenter_laser_input.dart';
import 'package:local_presenter/ui/presenter/widgets/slide_step_indicator.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'presentation_steps_test.dart' show StepImporter;
import 'projection_test.dart' as fakes;

class _ReplacementImporter extends fakes.Importer {
  final replacement = Completer<Presentation>();

  @override
  Future<List<String>> chooseFiles() async => ['exercicios.pdf'];

  @override
  Future<Presentation> importFiles(
    List<String> paths,
    void Function(ImportProgress) progress, {
    PptxImportMode mode = PptxImportMode.preserveSteps,
  }) => replacement.future;
}

void main() {
  testWidgets('jumps to a slide by number from the counter or Ctrl+G', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = PresentationRepositoryImpl(StepImporter());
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
    await vm.openProjection();
    await tester.pumpWidget(MaterialApp(home: PresenterView(viewModel: vm)));
    await tester.pumpAndSettle();

    final counter = find.byTooltip('Ir para um slide (Ctrl+G)');
    final input = find.byType(TextFormField);
    await tester.tap(counter);
    await tester.pumpAndSettle();
    final editor = tester.widget<EditableText>(find.byType(EditableText));
    expect(editor.focusNode.hasPrimaryFocus, isTrue);

    await tester.enterText(input, '3');
    await tester.tap(find.text('Ir para o slide'));
    await tester.pumpAndSettle();
    expect(find.text('Informe um número de 1 a 2.'), findsOneWidget);
    expect(repo.snapshot.slideIndex, 0);
    expect(editor.focusNode.hasPrimaryFocus, isTrue);

    await tester.enterText(input, '2');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();
    expect(input, findsNothing);
    expect(find.text('2 / 2'), findsOneWidget);
    expect(repo.audienceSnapshot.slideIndex, 1);
    expect(host.sent.last.current!.title, 'B');

    tester.view.physicalSize = const Size(800, 700);
    await tester.pumpAndSettle();
    expect(counter, findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.enterText(input, '1');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(input, findsNothing);
    expect(repo.snapshot.slideIndex, 1);

    await tester.tap(counter);
    await tester.pumpAndSettle();
    await tester.enterText(input, '1');
    await tester.tap(find.text('Ir para o slide'));
    await tester.pumpAndSettle();
    expect(repo.snapshot.slideIndex, 0);
    expect(repo.snapshot.stepIndex, 0);
    expect(host.sent.last.current!.title, 'A');

    await tester.pumpWidget(const SizedBox.shrink());
    await vm.shutdown();
    host.dispose();
    sharing.dispose();
  });

  testWidgets('lesson stopwatch follows the active class', (tester) async {
    tester.view.physicalSize = const Size(1024, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = PresentationRepositoryImpl(
      fakes.Importer(),
      classroom: ClassroomTools(
        lessonClock: LessonClock(
          stopwatch: WidgetsBinding.instance.samplingClock.stopwatch(),
        ),
      ),
    );
    final host = fakes.WindowHost();
    final sharing = fakes.Sharing();
    final vm = PresenterViewModel(
      repo,
      sharing,
      ProjectionRepositoryImpl(repo, host),
    );
    await tester.pumpWidget(MaterialApp(home: PresenterView(viewModel: vm)));
    final pause = find.byTooltip('Pausar cronômetro');
    final resume = find.byTooltip('Retomar cronômetro');
    final reset = find.byTooltip('Zerar cronômetro');
    expect(reset, findsNothing);

    await vm.demo();
    await tester.pump();
    expect(find.text('00:00'), findsOneWidget);
    await tester.pump(
      const Duration(hours: 1, minutes: 2, seconds: 3, milliseconds: 500),
    );
    expect(find.text('1:02:03'), findsOneWidget);
    await tester.tap(pause);
    await tester.pump();
    for (final width in [1215.0, 1216.0, 1024.0]) {
      tester.view.physicalSize = Size(width, 600);
      await tester.pump();
      expect(find.text('1:02:03'), findsOneWidget);
      expect(resume, findsOneWidget);
    }
    vm.next();
    vm.openReorder();
    await tester.pump(const Duration(seconds: 10));
    expect(find.text('1:02:03'), findsOneWidget);
    vm.closeReorder();
    await vm.openForAudience();
    await tester.pump();
    expect(resume, findsOneWidget);
    await tester.tap(resume);
    await tester.pump(const Duration(milliseconds: 499));
    expect(find.text('1:02:03'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.text('1:02:04'), findsOneWidget);
    await tester.tap(pause);
    await tester.tap(reset);
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('00:00'), findsOneWidget);
    await tester.tap(resume);
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('00:04'), findsOneWidget);
    await tester.tap(reset);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('00:02'), findsOneWidget);

    // Continues counting without resetting to 00:00 when switching between LivePanel, ReorderPanel, and SharingPanel
    await vm.stopSharing();
    await tester.pump();
    expect(vm.panel, PresenterPanel.live);
    expect(repo.snapshot.status, PresentationStatus.local);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('00:05'), findsOneWidget);

    vm.openReorder();
    await tester.pump(const Duration(seconds: 3));
    expect(vm.panel, PresenterPanel.reorder);
    expect(find.text('00:08'), findsOneWidget);

    vm.closeReorder();
    await vm.openForAudience();
    await tester.pump(const Duration(seconds: 3));
    expect(vm.panel, PresenterPanel.sharing);
    expect(find.text('00:11'), findsOneWidget);

    vm.closeSharingPanel();
    await tester.pump(const Duration(seconds: 3));
    expect(vm.panel, PresenterPanel.live);
    expect(find.text('00:14'), findsOneWidget);

    vm.end();
    await tester.pump();
    expect(reset, findsNothing);
    await vm.demo();
    await tester.pump();
    expect(find.text('00:00'), findsOneWidget);
    expect(pause, findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await vm.shutdown();
    host.dispose();
    sharing.dispose();
  });

  testWidgets('swaps the file while sharing and projecting', (tester) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final importer = _ReplacementImporter();
    final repo = PresentationRepositoryImpl(importer);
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
    vm.selectSlide(1);
    await vm.openProjection();
    await tester.pumpWidget(MaterialApp(home: PresenterView(viewModel: vm)));
    await tester.pumpAndSettle();
    final original = repo.audienceSnapshot;
    vm.lessonClock.setGoal(const Duration(minutes: 45));
    vm.lessonClock.setRunning(false);
    final url = vm.url;
    sharing.setConnections(3);
    await tester.pump();
    expect(find.text('Ao vivo · 3 conectados'), findsOneWidget);
    expect(find.byTooltip('● Ao vivo · 3 conectado(s)'), findsOneWidget);

    await tester.tap(find.byTooltip('Trocar arquivo'));
    await tester.pump();
    expect(vm.busy, isTrue);
    expect(find.text('Cancelar'), findsOneWidget);
    expect(find.text('2 / 3'), findsOneWidget);
    expect(repo.audienceSnapshot, same(original));
    expect(host.sent.last.current!.title, 'B');

    importer.replacement.complete(
      const Presentation(
        version: 'exercises',
        title: 'Exercícios',
        directory: 'exercises',
        slides: [
          Slide(
            fileName: 'a.png',
            path: 'exercises/a.png',
            title: 'Primeiro exercício',
            width: 1600,
            height: 900,
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(vm.busy, isFalse);
    expect(vm.isSharing, isTrue);
    expect(vm.url, url);
    expect(vm.connections, 3);
    expect(repo.audienceSnapshot.lesson, original.lesson);
    expect(vm.lessonClock.goal, const Duration(minutes: 45));
    expect(vm.lessonClock.running, isFalse);
    expect(repo.audienceSnapshot.position, (slideIndex: 0, stepIndex: 0));
    expect(vm.panel, PresenterPanel.live);
    expect(find.text('Exercícios'), findsOneWidget);
    expect(host.isOpen, isTrue);
    expect(host.sent.last.current!.path, 'exercises/a.png');
    expect(host.sent.last.showsSlide, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await vm.shutdown();
    host.dispose();
    sharing.dispose();
  });

  testWidgets(
    'laser follows the preview and accepts a new key or mouse button',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = PresentationRepositoryImpl(fakes.Importer());
      final host = fakes.WindowHost();
      final sharing = fakes.Sharing();
      final vm = PresenterViewModel(
        repo,
        sharing,
        ProjectionRepositoryImpl(repo, host),
      );
      await vm.demo();
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: PresenterView(viewModel: vm),
        ),
      );
      await tester.pumpAndSettle();
      final image = find.byType(PresenterLaserInput);
      final center = tester.getCenter(image);
      const mouseDevice = 1;
      final mouse = TestGesture(
        dispatcher: tester.sendEventToBinding,
        kind: PointerDeviceKind.mouse,
        device: mouseDevice,
      );
      MouseCursor? activeCursor() =>
          tester.binding.mouseTracker.debugDeviceActiveCursor(mouseDevice);
      await mouse.addPointer(location: center);
      await mouse.moveTo(center);
      expect(activeCursor(), SystemMouseCursors.basic);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.pumpAndSettle();
      expect(vm.laserEnabled, isTrue);
      expect(activeCursor(), SystemMouseCursors.none);
      expect(vm.laser.value?.x, closeTo(.5, .001));
      expect(vm.laser.value?.y, closeTo(.5, .001));
      expect(vm.laser.value?.stroke, isNull);
      await mouse.down(center);
      final firstStroke = vm.laser.value?.stroke;
      expect(firstStroke, isNotNull);
      await mouse.moveBy(const Offset(25, 0));
      await tester.pump(const Duration(milliseconds: 40));
      expect(vm.laser.value?.stroke, firstStroke);
      expect(vm.laser.value!.x, greaterThan(.5));
      await mouse.up();
      await mouse.down(center);
      expect(vm.laser.value?.stroke, isNot(firstStroke));
      await mouse.up();
      await mouse.moveTo(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(vm.laser.value, isNull);
      expect(activeCursor(), SystemMouseCursors.basic);
      await mouse.moveTo(center);
      await tester.pumpAndSettle();
      expect(activeCursor(), SystemMouseCursors.none);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.pumpAndSettle();
      expect(activeCursor(), SystemMouseCursors.basic);

      await tester.tap(find.byTooltip('Configurar laser'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButton<LaserShape>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mira').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alterar tecla · K'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.pumpAndSettle();
      expect(find.textContaining('Escolha outra tecla'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.f8);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      expect(vm.laserEnabled, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.f8);
      await tester.pumpAndSettle();
      expect(vm.laserEnabled, isTrue);
      expect(vm.laserSettings.appearance.shape, LaserShape.crosshair);
      await tester.sendKeyEvent(LogicalKeyboardKey.f8);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Configurar laser'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mouse'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<LaserMouseButton>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Botão lateral 4').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(vm.laserShortcut.mouseButton, LaserMouseButton.back);
      final sideButton = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kBackMouseButton,
      );
      await sideButton.down(tester.getCenter(image));
      await sideButton.up();
      await tester.pumpAndSettle();
      expect(vm.laserEnabled, isTrue);
      expect(vm.laser.value, isNotNull);
      expect(vm.laser.value?.appearance.shape, LaserShape.crosshair);
      expect(activeCursor(), SystemMouseCursors.none);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(vm.laser.value, isNull);
      expect(activeCursor(), SystemMouseCursors.basic);
      expect(tester.takeException(), isNull);
      await mouse.removePointer();
      await sideButton.removePointer();
      await tester.pumpWidget(const SizedBox.shrink());
      await vm.shutdown();
      host.dispose();
      sharing.dispose();
    },
  );

  testWidgets(
    'annotation tools draw, recolor, erase and undo on their slide step',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = PresentationRepositoryImpl(StepImporter());
      final host = fakes.WindowHost();
      final sharing = fakes.Sharing();
      final vm = PresenterViewModel(
        repo,
        sharing,
        ProjectionRepositoryImpl(repo, host),
      );
      await vm.demo();
      await tester.pumpWidget(MaterialApp(home: PresenterView(viewModel: vm)));
      await tester.pumpAndSettle();
      final surface = find.byType(PresenterAnnotationSurface);
      final center = tester.getCenter(surface);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      expect(find.byTooltip('Losango · D'), findsNothing);
      expect(find.byTooltip('Cor da anotação · Vermelho'), findsNothing);
      Finder iconButton(String tooltip) => find.byWidgetPredicate(
        (widget) => widget is IconButton && widget.tooltip == tooltip,
      );
      final annotate = iconButton('Anotar');
      Finder clearButton() => iconButton(
        vm.keepAnnotationsAcrossSteps
            ? 'Limpar anotações deste slide'
            : 'Limpar anotações desta etapa',
      );
      expect(find.byIcon(Icons.draw_outlined), findsOneWidget);
      expect(tester.widget<IconButton>(annotate).isSelected, isFalse);
      await tester.tap(annotate);
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(annotate).isSelected, isTrue);
      expect(find.byIcon(Icons.delete_sweep_outlined), findsOneWidget);
      expect(tester.widget<IconButton>(clearButton()).onPressed, isNull);
      await tester.tap(find.byTooltip('Cor da anotação · Vermelho'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(CheckedPopupMenuItem<AnnotationColor>, 'Azul'),
      );
      await tester.pumpAndSettle();
      for (final tool in [
        AnnotationTool.rectangle,
        AnnotationTool.ellipse,
        AnnotationTool.arrow,
        AnnotationTool.line,
        AnnotationTool.pen,
      ]) {
        await tester.sendKeyEvent(LogicalKeyboardKey(tool.keyId));
        await tester.pumpAndSettle();
        expect(vm.annotationTool, tool);
        await mouse.down(center - const Offset(60, 32));
        await mouse.moveTo(center + const Offset(60, 32));
        await tester.pump(const Duration(milliseconds: 35));
        expect(vm.visibleAnnotations.last.tool, tool);
        await mouse.up();
        await tester.pumpAndSettle();
        expect(vm.committedAnnotations.last.tool, tool);
        expect(vm.committedAnnotations.last.color, AnnotationColor.blue);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
      await tester.pumpAndSettle();
      await tester.tapAt(center);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.getRect(find.byType(TextField)).contains(center), isTrue);
      await tester.enterText(find.byType(TextField), 'resultado = 42');
      expect(
        vm.committedAnnotations.where(
          (mark) => mark.tool == AnnotationTool.text,
        ),
        isEmpty,
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(vm.committedAnnotations.last.text, 'resultado = 42');
      expect(vm.committedAnnotations, hasLength(6));
      expect(vm.annotationTool, AnnotationTool.text);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.pumpAndSettle();
      await tester.tapAt(center + const Offset(15, 6));
      await tester.pumpAndSettle();
      expect(vm.selectedAnnotation?.text, 'resultado = 42');
      await tester.tap(find.byTooltip('Cor da anotação · Azul'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(CheckedPopupMenuItem<AnnotationColor>, 'Verde'),
      );
      await tester.pumpAndSettle();
      expect(vm.committedAnnotations.last.color, AnnotationColor.green);
      expect(vm.committedAnnotations.first.color, AnnotationColor.blue);
      await tester.tap(find.byTooltip('Desfazer · Ctrl+Z'));
      await tester.pumpAndSettle();
      expect(vm.committedAnnotations.last.color, AnnotationColor.blue);
      await tester.tap(find.byTooltip('Refazer · Ctrl+Shift+Z'));
      await tester.pumpAndSettle();
      expect(vm.committedAnnotations.last.color, AnnotationColor.green);

      // Item F: annotations persist across steps of the same slide by default
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(repo.snapshot.slideIndex, 0);
      expect(repo.snapshot.stepIndex, 1);
      expect(vm.committedAnnotations, hasLength(6));

      // Clear on slide 2 and return on slide 1
      vm.selectSlide(1);
      await tester.pumpAndSettle();
      expect(repo.snapshot.slideIndex, 1);
      expect(vm.committedAnnotations, isEmpty);
      vm.selectSlide(0);
      await tester.pumpAndSettle();
      expect(repo.snapshot.slideIndex, 0);
      expect(vm.committedAnnotations, hasLength(6));

      // Toggling "Manter anotações nas etapas do slide" off separates step annotations
      final stepToggle = iconButton('Manter anotações nas etapas do slide');
      expect(tester.widget<IconButton>(stepToggle).isSelected, isTrue);
      expect(iconButton('Limpar anotações deste slide'), findsOneWidget);
      await tester.tap(stepToggle);
      await tester.pumpAndSettle();
      expect(vm.keepAnnotationsAcrossSteps, isFalse);
      expect(tester.widget<IconButton>(stepToggle).isSelected, isFalse);
      expect(iconButton('Limpar anotações desta etapa'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(vm.committedAnnotations, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(vm.committedAnnotations, hasLength(6));

      await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
      await tester.pumpAndSettle();
      await mouse.down(center - const Offset(15, 27));
      await mouse.moveTo(center + const Offset(15, 27));
      await mouse.up();
      await tester.pumpAndSettle();
      expect(vm.committedAnnotations.length, lessThan(6));
      await tester.tap(find.byTooltip('Desfazer · Ctrl+Z'));
      await tester.pumpAndSettle();
      expect(vm.committedAnnotations, hasLength(6));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(vm.annotationTool, AnnotationTool.pen);
      await tester.tap(clearButton());
      await tester.pumpAndSettle();
      expect(vm.committedAnnotations, isEmpty);
      expect(tester.widget<IconButton>(clearButton()).onPressed, isNull);
      await tester.tap(find.byTooltip('Desfazer · Ctrl+Z'));
      await tester.pumpAndSettle();
      expect(vm.committedAnnotations, hasLength(6));
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox.shrink());
      await vm.shutdown();
      host.dispose();
      sharing.dispose();
    },
  );

  testWidgets('edits marks and restores the shared whiteboard across slides', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = PresentationRepositoryImpl(StepImporter());
    final host = fakes.WindowHost();
    final sharing = fakes.Sharing();
    final vm = PresenterViewModel(
      repo,
      sharing,
      ProjectionRepositoryImpl(repo, host),
    );
    await vm.demo();
    await tester.pumpWidget(MaterialApp(home: PresenterView(viewModel: vm)));
    await tester.pumpAndSettle();
    Future<void> key(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    final surface = find.byType(PresenterAnnotationSurface);
    await key(LogicalKeyboardKey.keyA);
    var center = tester.getCenter(surface);
    for (var i = 0; i < 2; i++) {
      await tester.dragFrom(center, const Offset(65, 35));
      await tester.pumpAndSettle();
      expect(vm.annotationTool, AnnotationTool.arrow);
    }
    final original = vm.committedAnnotations.last;
    await key(LogicalKeyboardKey.escape);
    await tester.tapAt(center);
    expect(vm.selectedAnnotation, same(original));
    final drag = await tester.startGesture(center);
    await drag.moveBy(const Offset(50, 30));
    await drag.moveBy(const Offset(2000, 2000));
    await tester.pump(const Duration(milliseconds: 40));
    expect(vm.visibleAnnotations, hasLength(2));
    expect(vm.visibleAnnotations.last.points, isNot(original.points));
    expect(vm.committedAnnotations.last, same(original));
    await drag.up();
    await tester.pumpAndSettle();
    final moved = vm.selectedAnnotation!;
    expect(moved.points.last.x, closeTo(1, .001));
    expect(
      moved.points.last.x - moved.points.first.x,
      closeTo(original.points.last.x - original.points.first.x, .00001),
    );
    vm.undoAnnotation();
    expect(vm.committedAnnotations.last, same(original));
    vm.redoAnnotation();
    expect(vm.committedAnnotations.last, same(moved));
    await tester.pumpAndSettle();
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    await key(LogicalKeyboardKey.delete);
    expect(vm.committedAnnotations.single, same(moved));
    await key(LogicalKeyboardKey.keyT);
    for (final value in ['um', 'dois']) {
      await tester.tapAt(center);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), value);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }
    await key(LogicalKeyboardKey.keyV);
    final textPoint = center + const Offset(6, 5);
    Future<void> editText() async {
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tapAt(textPoint);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(textPoint);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    }

    await editText();
    expect(find.text('dois'), findsOneWidget);
    await key(LogicalKeyboardKey.keyW);
    await key(LogicalKeyboardKey.backspace);
    final editingPosition = vm.snapshot.position;
    await key(LogicalKeyboardKey.arrowRight);
    expect(vm.snapshot.position, editingPosition);
    expect(vm.snapshot.isWhiteboard, false);
    expect(vm.committedAnnotations, hasLength(3));
    await tester.enterText(find.byType(TextField), 'corrigido');
    await tester.tapAt(center - const Offset(24, 18));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(vm.committedAnnotations.last.text, 'corrigido');
    await editText();
    await tester.enterText(find.byType(TextField), '');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(vm.selectedAnnotation?.text, 'corrigido');
    await editText();
    await tester.enterText(find.byType(TextField), 'descartar');
    await key(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(vm.selectedAnnotation?.text, 'corrigido');
    await key(LogicalKeyboardKey.backspace);
    expect(vm.committedAnnotations, hasLength(2));
    await editText();
    await tester.enterText(find.byType(TextField), 'outra etapa');
    repo.next();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(vm.committedAnnotations, hasLength(2));
    vm.setKeepAnnotationsAcrossSteps(false);
    await tester.pumpAndSettle();
    expect(vm.committedAnnotations, isEmpty);
    await key(LogicalKeyboardKey.keyL);
    final position = vm.snapshot.position;
    await key(LogicalKeyboardKey.keyW);
    expect(vm.annotationTool, AnnotationTool.pen);
    expect(vm.canUndoAnnotation, false);
    center = tester.getCenter(surface);
    await tester.dragFrom(center, const Offset(50, -40));
    await tester.pumpAndSettle();
    final exercise = vm.committedAnnotations.single;
    await key(LogicalKeyboardKey.arrowRight);
    expect(vm.snapshot.position, position);
    await key(LogicalKeyboardKey.keyB);
    expect(vm.canAnnotate, false);
    await key(LogicalKeyboardKey.keyB);
    await tester.tap(find.byTooltip('Voltar aos slides · W'));
    await tester.pumpAndSettle();
    expect(vm.annotationTool, AnnotationTool.line);
    expect(vm.committedAnnotations, isEmpty);
    repo.selectSlide(1);
    await key(LogicalKeyboardKey.keyW);
    expect(vm.committedAnnotations.single, same(exercise));
    repo.end();
    repo.start();
    repo.toggleWhiteboard();
    expect(vm.committedAnnotations, isEmpty);
    expect(vm.canUndoAnnotation, false);
    await tester.pumpWidget(const SizedBox.shrink());
    await vm.shutdown();
    host.dispose();
    sharing.dispose();
  });

  testWidgets('compact presenter keeps slides, QR and projection accessible', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final repo = PresentationRepositoryImpl(fakes.Importer());
    final host = fakes.WindowHost();
    host.monitors.add(
      const ProjectionMonitor(
        id: 'second-external',
        name: r'\\.\DISPLAY3',
        bounds: Rect.fromLTWH(1920, 0, 1600, 900),
        scale: 1,
        isManager: false,
      ),
    );
    final projection = ProjectionRepositoryImpl(repo, host);
    final sharing = fakes.Sharing();
    final vm = PresenterViewModel(repo, sharing, projection);
    await vm.demo();
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: PresenterView(viewModel: vm),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Apresentação local'), findsNothing);
    expect(find.byTooltip('Trocar arquivo'), findsOneWidget);
    expect(find.byTooltip('Reorganizar slides'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Encerrar apresentação'));
    await tester.tap(find.byTooltip('Encerrar apresentação'));
    await tester.pumpAndSettle();
    expect(find.text('Encerrar a apresentação?'), findsOneWidget);
    await tester.tap(find.text('Continuar aula'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A seguir'));
    await tester.pumpAndSettle();
    expect(find.text('A seguir · 2'), findsOneWidget);
    await tester.tap(find.text('Fechar'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Atalhos'));
    await tester.tap(find.byTooltip('Atalhos'));
    await tester.pumpAndSettle();
    expect(find.text('Ctrl+Z'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Fechar'));
    await tester.pumpAndSettle();
    expect(repo.snapshot.status, PresentationStatus.local);
    expect(sharing.isRunning, isFalse);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyB);
    await tester.pumpAndSettle();
    expect(repo.snapshot.isBlack, isTrue);
    final shareButton = find.byTooltip('Iniciar compartilhamento');
    await tester.ensureVisible(shareButton);
    await tester.tap(shareButton);
    await tester.pumpAndSettle();
    expect(find.text('0 conexões ativas'), findsOneWidget);
    expect(repo.audienceSnapshot.isBlack, isTrue);
    expect(vm.isSharing, isTrue);
    sharing.setConnections(1);
    await tester.pumpAndSettle();
    expect(find.text('1 conexão ativa'), findsOneWidget);
    expect(repo.snapshot.status, PresentationStatus.presenting);
    vm.setAudienceNavigation(AudienceNavigation.review);
    await tester.pumpAndSettle();
    expect(host.isOpen, isFalse);
    expect(host.sent, isEmpty);

    await tester.tap(find.byTooltip('Projeção'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Monitor 3'));
    await tester.pumpAndSettle();
    expect(host.selectedMonitorId, 'second-external');
    expect(host.isOpen, isFalse);
    await tester.tap(find.text('Ativar projeção'));
    await tester.pumpAndSettle();
    expect(host.isOpen, isTrue);
    expect(host.sent.last.showInvitation, isFalse);
    expect(host.sent.last.invitationUrl, isNull);
    await tester.tap(find.byTooltip('Fechar seletor'));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    await tester.pumpAndSettle();
    expect(repo.snapshot.status, PresentationStatus.presenting);
    expect(repo.snapshot.navigation, AudienceNavigation.review);
    expect(repo.audienceSnapshot.isBlack, isTrue);
    expect(host.sent.last.isBlack, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.pumpAndSettle();
    vm.setAudienceNavigation(AudienceNavigation.free);
    await tester.pumpAndSettle();
    expect(repo.snapshot.navigation, AudienceNavigation.free);
    expect(host.sent.last.showsSlide, isTrue);

    await tester.tap(find.text('Todos os slides'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2  B'));
    await tester.pumpAndSettle();
    expect(repo.snapshot.slideIndex, 1);

    expect(find.text('Ao vivo · 1 conectado'), findsOneWidget);
    await tester.tap(find.byTooltip('Painel da aula'));
    await tester.pumpAndSettle();
    expect(find.text('Livre'), findsOneWidget);
    expect(find.text('Controle pelo celular'), findsOneWidget);
    await tester.tap(find.text('Fechar'));
    await tester.pumpAndSettle();

    final copyAddress = find.byTooltip('Copiar endereço (${sharing.url})');
    expect(find.text('192.168.1.10:8080'), findsOneWidget);
    String? copied;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.tap(copyAddress);
    await tester.pumpAndSettle();
    expect(copied, sharing.url);
    expect(find.text('Endereço copiado.'), findsOneWidget);

    final sentBeforePopover = host.sent.length;
    final qr = find.byTooltip('Mostrar QR no painel (Q)');
    await tester.tap(qr);
    await tester.pumpAndSettle();
    expect(
      tester.widget<QrImageView>(find.byType(QrImageView)).semanticsLabel,
      'QR Code para abrir ${sharing.url}',
    );
    expect(find.text('Todos os slides'), findsOneWidget);
    expect(host.sent.length, sentBeforePopover);
    await tester.tap(qr);
    await tester.pumpAndSettle();
    expect(find.byType(QrImageView), findsNothing);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyQ);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.keyQ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyQ);
    await tester.pumpAndSettle();
    expect(find.byType(QrImageView), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(QrImageView), findsNothing);
    expect(host.sent.length, sentBeforePopover);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    await tester.pumpAndSettle();
    await tester.tap(find.text('QR no canto do telão (Shift+Q)'));
    await tester.pumpAndSettle();
    expect(host.sent.last.invitationMode, ProjectionInvitationMode.corner);
    expect(host.sent.last.showsSlide, isTrue);
    expect(host.sent.last.showsInvitation, isTrue);
    expect(host.sent.last.invitationUrl, sharing.url);
    expect(repo.snapshot.slideIndex, 1);
    expect(host.sent.last.revision, repo.snapshot.revision);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.pumpAndSettle();
    expect(host.sent.last.showsSlide, isFalse);
    expect(host.sent.last.showsInvitation, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.pumpAndSettle();
    expect(host.sent.last.showsSlide, isTrue);
    expect(host.sent.last.showsInvitation, isTrue);
    expect(host.sent.last.slideIndex, 1);

    host.onCommand!('invitation');
    await tester.pumpAndSettle();
    expect(find.text('Todos os slides'), findsOneWidget);
    expect(host.sent.last.showsInvitation, isFalse);
    host.onCommand!('invitation');
    await tester.pumpAndSettle();
    expect(host.sent.last.showsInvitation, isTrue);
    await vm.stopSharing();
    await tester.pumpAndSettle();
    expect(sharing.isRunning, isFalse);
    expect(repo.snapshot.status, PresentationStatus.local);
    expect(repo.snapshot.slideIndex, 1);
    expect(host.isOpen, isTrue);
    expect(host.sent.last.showsSlide, isTrue);
    expect(host.sent.last.showInvitation, isFalse);
    expect(find.byTooltip('Mostrar QR no painel (Q)'), findsNothing);
    expect(host.sent.last.slideIndex, 1);

    await tester.tap(find.byTooltip('Projeção ativa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Desativar projeção'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ativar projeção'));
    await tester.pumpAndSettle();
    expect(host.isOpen, isTrue);
    await tester.tap(find.text('Desativar projeção'));
    await tester.pumpAndSettle();
    expect(host.isOpen, isFalse);
    await tester.tap(find.byTooltip('Fechar seletor'));
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(1024, 600);
    await tester.pumpAndSettle();
    final preview = tester.getRect(find.byType(PresenterAnnotationSurface));
    expect(preview.height, greaterThan(240));
    final blackout = tester.getRect(find.byTooltip('Tela preta (B)'));
    expect(blackout.bottom, lessThanOrEqualTo(600));
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(375, 844);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(2), disableAnimations: true),
          child: child!,
        ),
        home: PresenterView(viewModel: vm),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Projeção'));
    await tester.pumpAndSettle();
    expect(find.text('Ativar projeção'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await vm.shutdown();
    host.dispose();
    sharing.dispose();
  });

  testWidgets(
    'presenter navigates steps and offers static import only after choosing it',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const notes = 'Explique a primeira transação antes de avançar.';
      final importer = StepImporter(notes: notes);
      final repo = PresentationRepositoryImpl(importer);
      final host = fakes.WindowHost();
      final projection = ProjectionRepositoryImpl(repo, host);
      final sharing = fakes.Sharing();
      final vm = PresenterViewModel(repo, sharing, projection);
      await vm.demo();
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: PresenterView(viewModel: vm),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'UI stage 1');
      expect(find.text('1 / 2'), findsOneWidget);
      expect(find.bySemanticsLabel('Etapa 0 de 2'), findsOneWidget);
      final thumbnailSteps = find.byWidgetPredicate(
        (widget) => widget is SlideStepIndicator && widget.compact,
      );
      expect(tester.widget<SlideStepIndicator>(thumbnailSteps).stepCount, 2);
      expect(find.byType(SlideStepIndicator), findsNWidgets(2));
      expect(find.text('Próxima etapa · 1'), findsOneWidget);
      expect(find.text('Notas'), findsOneWidget);
      expect(find.text(notes), findsOneWidget);
      expect(find.text('Local'), findsOneWidget);
      final stage = tester.getRect(
        find
            .ancestor(
              of: find.byType(PresenterAnnotationSurface),
              matching: find.byType(ClipRRect),
            )
            .first,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.pumpAndSettle();
      final blackout = find.text('Tela preta ativa para a turma');
      expect(blackout, findsOneWidget);
      expect(
        tester.getRect(
          find.ancestor(of: blackout, matching: find.byType(ClipRRect)).first,
        ),
        stage,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Avançar para a próxima etapa'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'UI stage 2');
      expect(find.bySemanticsLabel('Etapa 1 de 2'), findsOneWidget);
      expect(find.text('Etapa anterior'), findsOneWidget);
      expect(tester.widget<SlideStepIndicator>(thumbnailSteps).currentStep, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'UI stage 3');
      expect(repo.snapshot.stepIndex, 2);
      await tester.tap(find.text('Próximo'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'UI stage 4');
      expect(repo.snapshot.slideIndex, 1);
      expect(find.text('Notas'), findsNothing);
      expect(find.text(notes), findsNothing);
      expect(find.bySemanticsLabel('Etapa 2 de 2'), findsNothing);
      expect(
        tester.widget<SlideStepIndicator>(thumbnailSteps).currentStep,
        isNull,
      );
      await tester.tap(find.text('Anterior'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'UI stage 5');
      expect(repo.snapshot.slideIndex, 0);
      expect(repo.snapshot.stepIndex, 2);
      expect(find.bySemanticsLabel('Etapa 2 de 2'), findsOneWidget);
      await tester.tap(find.byTooltip('Reorganizar slides'));
      await tester.pumpAndSettle();
      expect(vm.panel, PresenterPanel.reorder);
      await tester.tap(find.byTooltip('Mover slide 1 para depois'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Voltar à apresentação'));
      await tester.pumpAndSettle();
      expect(repo.snapshot.slideIndex, 1);
      expect(repo.snapshot.stepIndex, 2);
      final previous = vm.presentation;
      importer.unsupported = true;
      await vm.importPaths(['effects.pptx']);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'UI stage 6');
      expect(find.text('Abrir versão estática'), findsOneWidget);
      expect(find.textContaining('Slide 1: zoom'), findsOneWidget);
      expect(vm.presentation, same(previous));
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'UI stage 7');
      expect(vm.presentation, same(previous));
      await vm.importPaths(['effects.pptx']);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'UI stage 8');
      await tester.tap(find.text('Abrir versão estática'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'UI stage 9');
      expect(find.text('PPTX estático'), findsOneWidget);
      expect(vm.presentation!.isStaticPptx, isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await vm.shutdown();
      host.dispose();
      sharing.dispose();
    },
  );

  testWidgets(
    'absence of overflow in 375x844 (with textScaler 2.0), 1024x600, and 1440x960',
    (tester) async {
      final repo = PresentationRepositoryImpl(
        StepImporter(notes: 'Notas detalhadas da aula.'),
      );
      final host = fakes.WindowHost();
      final sharing = fakes.Sharing();
      final projection = ProjectionRepositoryImpl(repo, host);
      final vm = PresenterViewModel(repo, sharing, projection);
      await vm.demo();
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1;

      Future<void> checkSizes(String stateName) async {
        for (final size in [
          const Size(1440, 960),
          const Size(1024, 600),
          const Size(375, 844),
        ]) {
          tester.view.physicalSize = size;
          for (final scaler in [
            TextScaler.noScaling,
            if (size.width == 375) const TextScaler.linear(2.0),
          ]) {
            await tester.pumpWidget(
              MaterialApp(
                theme: appTheme(),
                home: MediaQuery(
                  data: MediaQueryData(size: size, textScaler: scaler),
                  child: PresenterView(viewModel: vm),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason:
                  'Overflow in $stateName at size $size with textScaler $scaler',
            );
          }
        }
      }

      // Normal local state
      await checkSizes('normal');

      // Whiteboard state
      vm.toggleWhiteboard();
      await checkSizes('whiteboard');
      vm.toggleWhiteboard();

      // SharingPanel state
      await vm.openForAudience();
      await checkSizes('sharing-panel');

      // Live sharing state with projection open
      await vm.openProjection();
      vm.closeSharingPanel();
      await checkSizes('live-sharing');

      await tester.pumpWidget(const SizedBox.shrink());
      await vm.shutdown();
      host.dispose();
      sharing.dispose();
    },
  );

  testWidgets(
    'presenter settings dialog opens without scrollbar exception and switches all tabs',
    (tester) async {
      final repo = PresentationRepositoryImpl(fakes.Importer());
      final host = fakes.WindowHost();
      final sharing = fakes.Sharing();
      final projection = ProjectionRepositoryImpl(repo, host);
      final vm = PresenterViewModel(repo, sharing, projection);
      await vm.demo();

      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: PresenterView(viewModel: vm),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Configurações'));
      await tester.pumpAndSettle();

      expect(find.text('Configurações'), findsOneWidget);
      expect(find.text('Aparência'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Switch to Alunos
      await tester.tap(find.text('Alunos'));
      await tester.pumpAndSettle();
      expect(find.text('Somente ao vivo'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Switch to Rede
      await tester.tap(find.text('Rede'));
      await tester.pumpAndSettle();
      expect(find.text('Rede e compartilhamento'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Switch to Laser
      await tester.tap(find.text('Laser'));
      await tester.pumpAndSettle();
      expect(find.text('Atalho'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Close dialog
      await tester.tap(find.byTooltip('Fechar configurações'));
      await tester.pumpAndSettle();
      expect(find.text('Configurações'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await vm.shutdown();
      host.dispose();
      sharing.dispose();
    },
  );

  testWidgets(
    'primary Compartilhar CTA appears in wide header and audience card',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = PresentationRepositoryImpl(fakes.Importer());
      final host = fakes.WindowHost();
      final sharing = fakes.Sharing();
      final vm = PresenterViewModel(
        repo,
        sharing,
        ProjectionRepositoryImpl(repo, host),
      );
      await vm.demo();
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: PresenterView(viewModel: vm),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(FilledButton, 'Compartilhar'), findsOneWidget);
      final cardCta = find.widgetWithText(
        FilledButton,
        'Compartilhar com a turma',
      );
      expect(cardCta, findsOneWidget);

      await tester.tap(cardCta);
      await tester.pumpAndSettle();
      expect(vm.isSharing, isTrue);
      expect(vm.panel, PresenterPanel.sharing);

      await vm.stopSharing();
      await tester.pumpAndSettle();
      expect(vm.isSharing, isFalse);

      // Narrow screen hides labeled header button, exposes CTA in Painel da aula dialog
      tester.view.physicalSize = const Size(800, 700);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, 'Compartilhar'), findsNothing);
      await tester.tap(find.byTooltip('Painel da aula'));
      await tester.pumpAndSettle();
      final dialogCta = find.widgetWithText(
        FilledButton,
        'Compartilhar com a turma',
      );
      expect(dialogCta, findsOneWidget);
      await tester.tap(dialogCta);
      await tester.pumpAndSettle();
      expect(find.text('Painel da aula'), findsNothing);
      expect(vm.isSharing, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      await vm.shutdown();
      host.dispose();
      sharing.dispose();
    },
  );

  testWidgets(
    'sharing with open projection stays on LivePanel with fullscreen QR and quick toggle',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = PresentationRepositoryImpl(fakes.Importer());
      final host = fakes.WindowHost();
      final sharing = fakes.Sharing();
      final vm = PresenterViewModel(
        repo,
        sharing,
        ProjectionRepositoryImpl(repo, host),
      );
      await vm.demo();
      await vm.openProjection();
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: PresenterView(viewModel: vm),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Compartilhar com a turma'));
      await tester.pumpAndSettle();

      expect(vm.isSharing, isTrue);
      expect(vm.panel, PresenterPanel.live);
      expect(vm.projectionInvitationMode, ProjectionInvitationMode.fullscreen);
      expect(
        host.sent.last.invitationMode,
        ProjectionInvitationMode.fullscreen,
      );
      expect(find.text('QR no telão'), findsOneWidget);

      await tester.tap(find.text('Canto'));
      await tester.pumpAndSettle();
      expect(vm.projectionInvitationMode, ProjectionInvitationMode.corner);
      expect(host.sent.last.invitationMode, ProjectionInvitationMode.corner);

      await tester.tap(find.text('Oculto'));
      await tester.pumpAndSettle();
      expect(vm.projectionInvitationMode, ProjectionInvitationMode.off);
      expect(host.sent.last.invitationMode, ProjectionInvitationMode.off);

      await tester.tap(find.text('Tela cheia'));
      await tester.pumpAndSettle();
      expect(vm.projectionInvitationMode, ProjectionInvitationMode.fullscreen);
      expect(
        host.sent.last.invitationMode,
        ProjectionInvitationMode.fullscreen,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await vm.shutdown();
      host.dispose();
      sharing.dispose();
    },
  );

  testWidgets(
    'whiteboard keeps layout stable at 1440x960 and manages pages and backgrounds',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = PresentationRepositoryImpl(fakes.Importer());
      final host = fakes.WindowHost();
      final sharing = fakes.Sharing();
      final vm = PresenterViewModel(
        repo,
        sharing,
        ProjectionRepositoryImpl(repo, host),
      );
      await vm.demo();
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: PresenterView(viewModel: vm),
        ),
      );
      await tester.pumpAndSettle();

      final stageFinder = find
          .ancestor(
            of: find.byType(PresenterAnnotationSurface),
            matching: find.byType(ClipRRect),
          )
          .first;
      final stopwatchFinder = find.text('00:00');
      final beforeStageTopLeft = tester.getTopLeft(stageFinder);
      final beforeStopwatchRect = tester.getRect(stopwatchFinder);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyW);
      await tester.pumpAndSettle();

      expect(vm.snapshot.isWhiteboard, isTrue);
      expect(tester.getTopLeft(stageFinder), beforeStageTopLeft);
      expect(tester.getRect(stopwatchFinder), beforeStopwatchRect);
      expect(find.byTooltip('Voltar aos slides · W'), findsOneWidget);
      expect(find.text('Página 1/1'), findsOneWidget);

      await tester.tap(find.text('+ Página'));
      await tester.pumpAndSettle();
      expect(vm.snapshot.whiteboardPage, 1);
      expect(vm.snapshot.whiteboardPageCount, 2);
      expect(find.text('Página 2/2'), findsOneWidget);

      await tester.tap(find.byTooltip('Página anterior do quadro'));
      await tester.pumpAndSettle();
      expect(vm.snapshot.whiteboardPage, 0);
      expect(find.text('Página 1/2'), findsOneWidget);

      await tester.tap(find.byTooltip('Próxima página do quadro'));
      await tester.pumpAndSettle();
      expect(vm.snapshot.whiteboardPage, 1);
      expect(find.text('Página 2/2'), findsOneWidget);

      await tester.tap(find.byTooltip('Fundo do quadro · Branco'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(
          CheckedPopupMenuItem<WhiteboardBackground>,
          'Grade',
        ),
      );
      await tester.pumpAndSettle();
      expect(vm.snapshot.whiteboardBackground, WhiteboardBackground.grid);

      await tester.tap(find.byTooltip('Fundo do quadro · Grade'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(
          CheckedPopupMenuItem<WhiteboardBackground>,
          'Lousa escura',
        ),
      );
      await tester.pumpAndSettle();
      expect(vm.snapshot.whiteboardBackground, WhiteboardBackground.dark);

      await tester.tap(find.byTooltip('Voltar aos slides · W'));
      await tester.pumpAndSettle();
      expect(vm.snapshot.isWhiteboard, isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
      await vm.shutdown();
      host.dispose();
      sharing.dispose();
    },
  );
}

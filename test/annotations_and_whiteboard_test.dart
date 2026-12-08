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
import 'package:local_presenter/data/services/server/lan_server_service.dart';
import 'package:local_presenter/data/services/viewer/audience_snapshot_decoder.dart';
import 'package:local_presenter/domain/entities/laser.dart';
import 'package:local_presenter/domain/entities/presentation.dart';
import 'package:local_presenter/domain/entities/projection.dart';
import 'package:local_presenter/domain/entities/slide_annotation.dart';
import 'package:local_presenter/ui/presenter/presenter_view_model.dart';
import 'package:local_presenter/ui/presenter/widgets/annotation_toolbar.dart';
import 'package:local_presenter/ui/widgets/laser_overlay.dart';
import 'package:local_presenter/ui/widgets/laser_trail.dart';
import 'package:local_presenter/ui/widgets/slide_annotation_overlay.dart';
import 'package:local_presenter/ui/widgets/whiteboard.dart';

import 'projection_test.dart' as fakes;

final Uint8List _png1x1 = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

class _FastImporter extends SlideImportService {
  _FastImporter(this._dir) : super(directoryProvider: () async => _dir);
  final Directory _dir;

  @override
  Future<Presentation> demo(void Function(ImportProgress) progress) async {
    final file = File('${_dir.path}${Platform.pathSeparator}demo0.png')
      ..writeAsBytesSync(_png1x1);
    return Presentation(
      version: 'fast_demo',
      title: 'Demo',
      directory: _dir.path,
      slides: [
        Slide(
          fileName: 'demo0.png',
          path: file.path,
          width: 1600,
          height: 900,
          title: 'Slide 1',
        ),
      ],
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
      width: 1,
      height: 1,
      title: title,
    );
  }

  @override
  Future<void> close() async {}
}

class _FakeClipboard implements ClipboardImageService {
  _FakeClipboard(this.bytes);
  final Uint8List? bytes;

  @override
  Future<Uint8List?> readImageBytes() async => bytes;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Highlighter and stroke widths', () {
    test('serializes and deserializes highlighter and all stroke widths', () {
      for (final width in AnnotationStrokeWidth.values) {
        final mark = SlideAnnotation(
          AnnotationTool.highlighter,
          const [(x: 0.1, y: 0.2), (x: 0.5, y: 0.2), (x: 0.8, y: 0.3)],
          color: AnnotationColor.yellow,
          strokeWidth: width,
        );
        final json = mark.toJson();
        if (width == AnnotationStrokeWidth.medium) {
          expect(json.containsKey('width'), isFalse);
        } else {
          expect(json['width'], width.name);
        }
        final decoded = SlideAnnotation.fromJson(json);
        expect(decoded.tool, AnnotationTool.highlighter);
        expect(decoded.color, AnnotationColor.yellow);
        expect(decoded.strokeWidth, width);
        expect(decoded.points, mark.points);

        final recolored = decoded.withColor(AnnotationColor.blue);
        expect(recolored.strokeWidth, width);
        final translated = recolored.translated(0.05, -0.05);
        expect(translated.strokeWidth, width);
        final resized = translated.withStrokeWidth(AnnotationStrokeWidth.thin);
        expect(resized.strokeWidth, AnnotationStrokeWidth.thin);
      }

      // Single-point highlighter mark is accepted, matching pen semantics.
      final singlePoint = SlideAnnotation.fromJson({
        'tool': 'highlighter',
        'points': [
          [0.25, 0.5],
        ],
        'width': 'thick',
      });
      expect(singlePoint.tool, AnnotationTool.highlighter);
      expect(singlePoint.strokeWidth, AnnotationStrokeWidth.thick);
    });

    test('AnnotationGeometry scales width and highlighter hit-testing', () {
      const slideSize = Size(1000, 500);
      final thin = AnnotationGeometry(
        const SlideAnnotation(
          AnnotationTool.highlighter,
          [(x: 0.2, y: 0.5), (x: 0.8, y: 0.5)],
          strokeWidth: AnnotationStrokeWidth.thin,
        ),
        slideSize,
      );
      final medium = AnnotationGeometry(
        const SlideAnnotation(
          AnnotationTool.highlighter,
          [(x: 0.2, y: 0.5), (x: 0.8, y: 0.5)],
          strokeWidth: AnnotationStrokeWidth.medium,
        ),
        slideSize,
      );
      final thick = AnnotationGeometry(
        const SlideAnnotation(
          AnnotationTool.highlighter,
          [(x: 0.2, y: 0.5), (x: 0.8, y: 0.5)],
          strokeWidth: AnnotationStrokeWidth.thick,
        ),
        slideSize,
      );
      expect(thin.width, lessThan(medium.width));
      expect(medium.width, lessThan(thick.width));
      expect(thick.hits(const Offset(500, 250)), isTrue);
      // Thick highlighter has wider hit radius (~width * 1.6 + 4 > 13px).
      expect(thick.hits(const Offset(500, 260)), isTrue);
      expect(thick.hits(const Offset(500, 310)), isFalse);

      expect(
        annotationTextSize(slideSize, AnnotationStrokeWidth.thin),
        lessThan(annotationTextSize(slideSize, AnnotationStrokeWidth.thick)),
      );
    });

    testWidgets('SlideAnnotationOverlay paints highlighter and stroke widths', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 450,
              child: SlideAnnotationOverlay(
                slideSize: Size(1600, 900),
                marks: [
                  SlideAnnotation(
                    AnnotationTool.highlighter,
                    [(x: 0.1, y: 0.2), (x: 0.6, y: 0.2)],
                    color: AnnotationColor.yellow,
                    strokeWidth: AnnotationStrokeWidth.thick,
                  ),
                  SlideAnnotation(
                    AnnotationTool.pen,
                    [(x: 0.1, y: 0.4), (x: 0.5, y: 0.4)],
                    color: AnnotationColor.blue,
                    strokeWidth: AnnotationStrokeWidth.thin,
                  ),
                  SlideAnnotation(
                    AnnotationTool.highlighter,
                    [(x: 0.3, y: 0.7)],
                    color: AnnotationColor.green,
                    strokeWidth: AnnotationStrokeWidth.medium,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(
        find.descendant(
          of: find.byType(SlideAnnotationOverlay),
          matching: find.byType(CustomPaint),
        ),
        findsOneWidget,
      );
    });
  });

  group('Multi-page whiteboard, backgrounds, pasted image and LAN sync', () {
    testWidgets(
      'Whiteboard renders all 5 backgrounds and backgroundImage; AnnotationToolbar controls pages and backgrounds',
      (tester) async {
        final dir = Directory.systemTemp.createTempSync('lp_wb_test_');
        addTearDown(() => dir.deleteSync(recursive: true));
        final pngBytes = _png1x1;
        final importer = _FastImporter(dir);
        final repo = PresentationRepositoryImpl(importer);
        final host = fakes.WindowHost();
        final sharing = fakes.Sharing();
        final vm = PresenterViewModel(
          repo,
          sharing,
          ProjectionRepositoryImpl(repo, host),
          clipboardImageService: _FakeClipboard(pngBytes),
        );

        await vm.demo();
        vm.showPanel(PresenterPanel.live);
        vm.toggleWhiteboard();
        expect(vm.snapshot.isWhiteboard, isTrue);

        // Pump AnnotationToolbar and verify multi-page & background UI controls.
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: AnnotationToolbar(viewModel: vm),
              ),
            ),
          ),
        );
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

        // Contrast auto-adjustment when switching to/from dark background.
        vm.setAnnotationColor(AnnotationColor.black);
        expect(vm.annotationColor, AnnotationColor.black);
        vm.setWhiteboardBackground(WhiteboardBackground.dark);
        expect(vm.annotationColor, AnnotationColor.white);
        vm.setWhiteboardBackground(WhiteboardBackground.dots);
        expect(vm.annotationColor, AnnotationColor.black);

        // Verify all 5 backgrounds in AnnotationToolbar menu.
        await tester.tap(find.byTooltip(RegExp('^Fundo do quadro')));
        await tester.pumpAndSettle();
        expect(find.text('Branco'), findsOneWidget);
        expect(find.text('Grade'), findsOneWidget);
        expect(find.text('Pontilhado'), findsAtLeastNWidgets(1));
        expect(find.text('Pautado'), findsOneWidget);
        expect(find.text('Lousa escura'), findsOneWidget);
        await tester.tap(
          find.byType(CheckedPopupMenuItem<WhiteboardBackground>).last,
        );
        await tester.pumpAndSettle();
        expect(vm.snapshot.whiteboardBackground, WhiteboardBackground.dark);

        // Paste image onto whiteboard via toolbar button and verify removal button.
        await tester.tap(find.text('Colar imagem (Ctrl+V)'));
        await tester.pumpAndSettle();
        expect(vm.snapshot.whiteboardImage, isNotNull);
        expect(find.text('Remover imagem'), findsOneWidget);

        // Verify Whiteboard widget renders all 5 backgrounds + backgroundImage.
        for (final bg in WhiteboardBackground.values) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Center(
                  child: Whiteboard(
                    background: bg,
                    backgroundImage: const ColoredBox(
                      key: ValueKey('wb-bg-image'),
                      color: Colors.amber,
                    ),
                  ),
                ),
              ),
            ),
          );
          final coloredBox = tester.widget<ColoredBox>(
            find
                .descendant(
                  of: find.byType(Whiteboard),
                  matching: find.byType(ColoredBox),
                )
                .first,
          );
          expect(
            coloredBox.color,
            bg == WhiteboardBackground.dark
                ? const Color(0xFF1A2421)
                : Colors.white,
          );
          expect(
            find.descendant(
              of: find.byType(Whiteboard),
              matching: find.byType(CustomPaint),
            ),
            bg == WhiteboardBackground.grid ||
                    bg == WhiteboardBackground.dots ||
                    bg == WhiteboardBackground.lined
                ? findsOneWidget
                : findsNothing,
          );
          expect(find.byKey(const ValueKey('wb-bg-image')), findsOneWidget);
        }

        await tester.pumpWidget(const SizedBox.shrink());
        await vm.shutdown();
        host.dispose();
        sharing.dispose();
      },
    );

    test(
      'pasted whiteboard image syncs via AudienceSnapshotMessage/Decoder, ProjectionSnapshot, and LanServerService',
      () async {
        HttpOverrides.global = null;
        final dir = await Directory.systemTemp.createTemp('lp_wb_lan_');
        addTearDown(() => dir.delete(recursive: true));
        final pngBytes = _png1x1;
        final importer = SlideImportService(directoryProvider: () async => dir);
        final repo = PresentationRepositoryImpl(importer);
        final server = LanServerService(
          repo,
          loadViewer: () async => {
            'flutter_bootstrap.js': Uint8List.fromList(utf8.encode('// ok')),
          },
        );
        addTearDown(() async {
          await server.stop();
          await repo.close();
        });

        await repo.loadDemo((_) {}, presentLocally: true);
        await server.start(preferredPort: 0);
        repo.start();
        repo.toggleWhiteboard();
        repo.addWhiteboardPage();
        repo.selectWhiteboardPage(1);
        repo.setWhiteboardBackground(WhiteboardBackground.dots);
        await repo.pasteImageToWhiteboard(pngBytes);

        final snapshot = repo.audienceSnapshot;
        expect(snapshot.isWhiteboard, isTrue);
        expect(snapshot.whiteboardPage, 1);
        expect(snapshot.whiteboardPageCount, 2);
        expect(snapshot.whiteboardBackground, WhiteboardBackground.dots);
        expect(snapshot.whiteboardImage, isNotNull);

        // Verify AudienceSnapshotMessage -> AudienceSnapshotDecoder round-trip.
        final wire =
            jsonDecode(jsonEncode(AudienceSnapshotMessage.encode(snapshot)))
                as Map<String, dynamic>;
        final decoded = AudienceSnapshotDecoder.decode(wire);
        expect(decoded.isWhiteboard, isTrue);
        expect(decoded.whiteboardPage, 1);
        expect(decoded.whiteboardPageCount, 2);
        expect(decoded.whiteboardBackground, WhiteboardBackground.dots);
        expect(decoded.whiteboardImage, isNotNull);
        expect(
          decoded.whiteboardImage!.url,
          '/slides/${snapshot.presentation!.version}/${snapshot.whiteboardImage!.fileName}',
        );

        // Verify ProjectionSnapshot round-trip.
        final projection = ProjectionSnapshot.fromJson(
          ProjectionSnapshot.fromPresentation(snapshot).toJson(),
        );
        expect(projection.isWhiteboard, isTrue);
        expect(projection.whiteboardPage, 1);
        expect(projection.whiteboardPageCount, 2);
        expect(projection.whiteboardBackground, WhiteboardBackground.dots);
        expect(projection.whiteboardImage?.path, snapshot.whiteboardImage!.path);

        // Verify LanServerService serves the whiteboard image on the active page.
        final client = HttpClient();
        addTearDown(() => client.close(force: true));
        final uri = Uri.parse(
          'http://127.0.0.1:${server.port}${decoded.whiteboardImage!.url}',
        );
        final okResp = await (await client.getUrl(uri)).close();
        expect(okResp.statusCode, HttpStatus.ok);
        final servedBytes = await okResp.fold<List<int>>(
          <int>[],
          (acc, chunk) => acc..addAll(chunk),
        );
        expect(servedBytes, isNotEmpty);

        // When blackout is active, whiteboard image endpoint returns 404.
        repo.toggleBlack();
        final blackResp = await (await client.getUrl(uri)).close();
        await blackResp.drain<void>();
        expect(blackResp.statusCode, HttpStatus.notFound);
      },
    );
  });

  group('LaserShape.spotlight and LaserTrail', () {
    testWidgets(
      'LaserOverlay renders spotlight CustomPaint and LaserTrail skips trail segments for spotlight',
      (tester) async {
        final laser = ValueNotifier<LaserMark?>(
          const LaserMark(
            x: 0.4,
            y: 0.6,
            stroke: 1,
            appearance: (
              shape: LaserShape.spotlight,
              color: LaserColor.yellow,
              size: LaserSize.large,
            ),
          ),
        );
        addTearDown(laser.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: SizedBox(
              width: 800,
              height: 450,
              child: LaserOverlay(
                position: laser,
                slideSize: const Size(1600, 900),
              ),
            ),
          ),
        );

        // Move spotlight within the same stroke: LaserTrail must NOT create a trail CustomPaint.
        laser.value = const LaserMark(
          x: 0.7,
          y: 0.3,
          stroke: 1,
          appearance: (
            shape: LaserShape.spotlight,
            color: LaserColor.yellow,
            size: LaserSize.large,
          ),
        );
        await tester.pump();

        expect(
          find.descendant(
            of: find.byType(LaserTrail),
            matching: find.byType(CustomPaint),
          ),
          findsNothing,
        );
        expect(find.byType(LaserMarker), findsNothing);
        expect(
          find.descendant(
            of: find.byType(LaserOverlay),
            matching: find.byType(CustomPaint),
          ),
          findsOneWidget,
        );

        // Contrast: switching to LaserShape.dot with stroke samples creates a trail CustomPaint.
        laser.value = const LaserMark(x: 0.2, y: 0.2, stroke: 2);
        await tester.pump();
        laser.value = const LaserMark(x: 0.5, y: 0.5, stroke: 2);
        await tester.pump();
        expect(
          find.descendant(
            of: find.byType(LaserTrail),
            matching: find.byType(CustomPaint),
          ),
          findsOneWidget,
        );
      },
    );
  });
}

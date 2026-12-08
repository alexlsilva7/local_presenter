import 'package:local_presenter/data/services/server/audience_snapshot_message.dart';
import 'package:local_presenter/data/services/viewer/audience_snapshot_decoder.dart';

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:local_presenter/core/exceptions/unsupported_pptx_effects.dart';
import 'package:local_presenter/data/repositories/presentation/presentation_repository_impl.dart';
import 'package:local_presenter/data/repositories/projection/projection_repository_impl.dart';
import 'package:local_presenter/data/repositories/settings/recent_presentations.dart';
import 'package:local_presenter/data/services/import/slide_import_service.dart';
import 'package:local_presenter/data/services/server/lan_server_service.dart';
import 'package:local_presenter/domain/entities/pptx_import.dart';
import 'package:local_presenter/domain/entities/audience_navigation.dart';
import 'package:local_presenter/domain/entities/presentation.dart';
import 'package:local_presenter/domain/entities/projection.dart';
import 'package:local_presenter/domain/entities/recent_presentation.dart';
import 'package:local_presenter/domain/entities/slide_annotation.dart';
import 'package:local_presenter/ui/presenter/presenter_view_model.dart';
import 'package:local_presenter/ui/widgets/whiteboard.dart';

import 'projection_test.dart' as fakes;

class StepImporter extends SlideImportService {
  bool unsupported = false;
  PptxImportMode? lastMode;
  final String directory;
  final String notes;
  StepImporter({this.directory = 'slides', this.notes = ''});
  Presentation deck({bool static = false}) => Presentation(
    version: 'steps',
    title: 'Aula',
    directory: directory,
    isStaticPptx: static,
    slides: [
      Slide.withFrames(
        title: 'A',
        notes: notes,
        frames: [
          for (var i = 0; i < (static ? 1 : 3); i++)
            SlideFrame(
              fileName: 'a$i.png',
              path: '$directory/a$i.png',
              width: 1600,
              height: 900,
            ),
        ],
      ),
      Slide(
        fileName: 'b.png',
        path: '$directory/b.png',
        width: 1600,
        height: 900,
        title: 'B',
      ),
    ],
  );
  @override
  Future<Presentation> demo(void Function(ImportProgress) progress) async =>
      deck();
  @override
  Future<Presentation> importFiles(
    List<String> paths,
    void Function(ImportProgress) progress, {
    PptxImportMode mode = PptxImportMode.preserveSteps,
  }) async {
    lastMode = mode;
    if (unsupported && mode == PptxImportMode.preserveSteps) {
      throw UnsupportedPptxEffects([const PptxCompatibilityIssue(1, 'zoom')]);
    }
    return deck(static: mode == PptxImportMode.staticSlides);
  }

  @override
  Future<void> close() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  test(
    'step navigation, boundaries, black mode, selection, reorder and restart',
    () async {
      final repo = PresentationRepositoryImpl(StepImporter());
      addTearDown(repo.close);
      await repo.loadDemo((_) {});
      repo.start();
      void position(int slide, int step) {
        expect(repo.snapshot.slideIndex, slide);
        expect(repo.snapshot.stepIndex, step);
      }

      repo.previous();
      position(0, 0);
      repo.next();
      position(0, 1);
      expect(repo.snapshot.positionLabel, 'Slide 1 de 2 · Etapa 1 de 2');
      repo.toggleBlack();
      repo.toggleBlack();
      position(0, 1);
      repo.next();
      position(0, 2);
      repo.next();
      position(1, 0);
      final revision = repo.snapshot.revision;
      repo.next();
      position(1, 0);
      expect(repo.snapshot.revision, revision);
      expect(repo.snapshot.status, PresentationStatus.presenting);
      repo.previous();
      position(0, 2);
      repo.previous();
      position(0, 1);
      repo.selectSlide(0);
      position(0, 0);
      repo.next();
      repo.end();
      repo.reorder(0, 1);
      position(1, 1);
      expect(repo.snapshot.currentSlide!.title, 'A');
      expect(repo.snapshot.currentSlide!.frames.length, 3);
      repo.start();
      position(0, 0);
    },
  );

  test(
    'LAN and projector encode the current step with their own preload limits',
    () async {
      final repo = PresentationRepositoryImpl(StepImporter());
      addTearDown(repo.close);
      await repo.loadDemo((_) {});
      repo.start();
      repo.next();
      final lan = AudienceSnapshotDecoder.decode(
        jsonDecode(jsonEncode(AudienceSnapshotMessage.encode(repo.snapshot)))
            as Map<String, dynamic>,
      );
      expect(lan.stepIndex, 1);
      expect(lan.currentFrame!.url, '/slides/steps/a1.png');
      final wire = jsonDecode(
        jsonEncode(AudienceSnapshotMessage.encode(repo.snapshot)),
      ) as Map<String, dynamic>;
      expect(wire['protocolVersion'], 1);
      final legacy = jsonDecode(jsonEncode(wire)) as Map<String, dynamic>;
      legacy.remove('protocolVersion');
      final legacySnapshot = AudienceSnapshotDecoder.decode(legacy);
      expect(legacySnapshot.currentFrame!.url, '/slides/steps/a1.png');
      final olderClient = AudienceSnapshotDecoder.decode({
        'instance': 'legacy',
        'revision': 1,
        'status': 'presenting',
        'slideIndex': 0,
        'isBlack': false,
        'presentation': {
          'version': 'legacy',
          'title': 'Aula',
          'slides': [
            {
              'url': '/slides/legacy/a.png',
              'title': 'A',
              'width': 10,
              'height': 10,
            },
          ],
        },
      });
      expect(olderClient.currentFrame!.url, '/slides/legacy/a.png');
      expect(olderClient.stepIndex, 0);
      final unsupported = jsonDecode(jsonEncode(wire)) as Map<String, dynamic>;
      unsupported['protocolVersion'] = 2;
      expect(
        () => AudienceSnapshotDecoder.decode(unsupported),
        throwsFormatException,
      );
      final publicSlide =
          (wire['presentation'] as Map<String, dynamic>)['slides'][0]
              as Map<String, dynamic>;
      expect(publicSlide['url'], '/slides/steps/a1.png');
      expect((publicSlide['frames'] as List).length, 1);
      expect(lan.current!.stepCount, 3);
      expect(lan.neighbors, isEmpty);
      expect(lan.preload, ['/slides/steps/a2.png', '/slides/steps/b.png']);
      expect(lan.at(lan.position).preload, lan.preload);
      expect(olderClient.preload, isEmpty);
      final invalidPreload = {
        ...wire,
        'preload': ['https://example.com/a.png'],
      };
      expect(
        () => AudienceSnapshotDecoder.decode(invalidPreload),
        throwsFormatException,
      );
      final local = ProjectionSnapshot.fromJson(
        ProjectionSnapshot.fromPresentation(repo.snapshot).toJson(),
      );
      expect(local.stepIndex, 1);
      expect(local.current!.path, 'slides/a1.png');
      expect(local.neighbors.map((f) => f.path), [
        'slides/a0.png',
        'slides/a2.png',
      ]);
      final bad = jsonDecode(
        jsonEncode(AudienceSnapshotMessage.encode(repo.snapshot)),
      ) as Map<String, dynamic>;
      bad['stepIndex'] = 3;
      expect(() => AudienceSnapshotDecoder.decode(bad), throwsFormatException);
      expect(
        jsonEncode(AudienceSnapshotMessage.encode(repo.snapshot)),
        isNot(contains('"path"')),
      );
    },
  );

  test(
    'incompatible PPTX preserves the deck until explicit static retry',
    () async {
      final importer = StepImporter()..unsupported = true;
      final repo = PresentationRepositoryImpl(importer);
      final host = fakes.WindowHost();
      final projection = ProjectionRepositoryImpl(repo, host);
      final sharing = fakes.Sharing();
      final vm = PresenterViewModel(repo, sharing, projection);
      addTearDown(() async {
        await vm.shutdown();
        host.dispose();
        sharing.dispose();
      });
      await vm.demo();
      final previous = vm.presentation;
      await vm.importPaths(['unsupported.pptx']);
      expect(vm.presentation, same(previous));
      expect(vm.compatibilityIssues.single.slideNumber, 1);
      expect(importer.lastMode, PptxImportMode.preserveSteps);
      vm.dismissCompatibility();
      expect(vm.compatibilityIssues, isEmpty);
      expect(vm.presentation, same(previous));
      await vm.importPaths(['unsupported.pptx']);
      await vm.importStaticVersion();
      expect(vm.error, isNull);
      expect(vm.compatibilityIssues, isEmpty);
      expect(importer.lastMode, PptxImportMode.staticSlides);
      expect(vm.presentation!.isStaticPptx, isTrue);
      expect(vm.presentation!.slides.first.frames.length, 1);
    },
  );

  test(
    'recent source groups survive restart and missing files can be removed',
    () async {
      final dir = await Directory.systemTemp.createTemp('presenter_recents_');
      addTearDown(() => dir.delete(recursive: true));
      final history = FileRecentPresentations(
        directoryProvider: () async => dir,
      );
      final host = fakes.WindowHost();
      final sharing = fakes.Sharing();
      addTearDown(host.dispose);
      addTearDown(sharing.dispose);
      PresenterViewModel createPresenter() {
        final repo = PresentationRepositoryImpl(StepImporter());
        return PresenterViewModel(
          repo,
          sharing,
          ProjectionRepositoryImpl(repo, host),
          recentPresentations: history,
        );
      }

      final first = createPresenter();
      final pictures = [
        for (final name in ['second.png', 'first.png'])
          await File('${dir.path}${Platform.pathSeparator}$name')
              .writeAsString(name),
      ];
      final group = pictures.map((file) => file.path).toList();
      await first.importPaths(group);
      for (var index = 0; index < 10; index++) {
        await first.importPaths(['lesson-$index.pdf']);
      }
      expect(first.recents, hasLength(10));
      expect(first.recents.any((entry) => entry.paths.length == 2), isFalse);
      await first.importPaths(group);
      await first.shutdown();

      final reopened = createPresenter();
      addTearDown(reopened.shutdown);
      await reopened.initialize();
      expect(reopened.recents, hasLength(10));
      expect(reopened.recents.first.paths, group);
      final recent = reopened.recents.first;
      await reopened.openRecent(recent);
      expect(reopened.panel, PresenterPanel.live);
      expect(reopened.snapshot.status, PresentationStatus.local);
      expect(reopened.recents, hasLength(10));
      reopened.end();

      await pictures.last.delete();
      await reopened.openRecent(reopened.recents.first);
      expect(reopened.panel, PresenterPanel.home);
      expect(reopened.error, contains('Arquivo não encontrado'));
      await reopened.removeRecent(reopened.recents.first);
      expect(reopened.recents, hasLength(9));
    },
  );

  test('free navigation serves every frame and late viewers receive the current step', () async {
    final dir = await Directory.systemTemp.createTemp('lp_step_server_');
    for (final name in ['a0.png', 'a1.png', 'a2.png', 'b.png']) {
      await File('${dir.path}/$name').writeAsString(name);
    }
    final repo = PresentationRepositoryImpl(StepImporter(directory: dir.path));
    final server = LanServerService(
      repo,
      loadViewer: () async => {
        'index.html': utf8.encode('viewer'),
        'flutter_bootstrap.js': utf8.encode('bootstrap'),
      },
    );
    final client = HttpClient();
    final sockets = <WebSocket>[];
    addTearDown(() async {
      for (final s in sockets) {
        await s.close();
      }
      client.close(force: true);
      await server.stop();
      await repo.close();
      await dir.delete(recursive: true);
    });
    await repo.loadDemo((_) {}, presentLocally: true);
    repo.next();
    await server.start(preferredPort: 0);
    final origin = 'http://127.0.0.1:${server.port}';
    final local = await (await client.getUrl(
      Uri.parse('$origin/api/presentation'),
    )).close();
    final waiting = jsonDecode(await utf8.decoder.bind(local).join());
    expect(waiting['status'], 'waiting');
    expect(waiting['presentation'], isNull);
    final hiddenSlide = await (await client.getUrl(
      Uri.parse('$origin/slides/steps/a1.png'),
    )).close();
    expect(hiddenSlide.statusCode, 404);
    await hiddenSlide.drain<void>();
    repo.shareCurrentPosition();
    repo.setNavigation(AudienceNavigation.free);
    for (final name in ['a0.png', 'a1.png', 'a2.png', 'b.png']) {
      final response = await (await client.getUrl(
        Uri.parse('$origin/slides/steps/$name'),
      )).close();
      expect(response.statusCode, 200);
      expect(await utf8.decoder.bind(response).join(), name);
    }
    for (var i = 0; i < 2; i++) {
      final socket = await WebSocket.connect(
        'ws://127.0.0.1:${server.port}/ws',
      );
      sockets.add(socket);
      final state =
          jsonDecode(await socket.first as String) as Map<String, dynamic>;
      expect(state['stepIndex'], i + 1);
      expect(state['slideIndex'], 0);
      repo.next();
    }
    final forbidden = await (await client.getUrl(
      Uri.parse('$origin/slides/steps/source.pptx'),
    )).close();
    expect(forbidden.statusCode, 404);
    await forbidden.drain<void>();
  });

  test(
    'RecentPresentations.isTemporaryPath detects internal temp deck directories and filters them from persistence',
    () async {
      expect(
        RecentPresentations.isTemporaryPath(
          r'C:\Users\AppData\Local\Temp\local_presenter\deck_abc\slide.png',
        ),
        isTrue,
      );
      expect(
        RecentPresentations.isTemporaryPath(
          '/tmp/local_presenter/deck_123/slide.png',
        ),
        isTrue,
      );
      expect(
        RecentPresentations.isTemporaryPath(
          r'C:\Documents\local_presenter\presentation.pdf',
        ),
        isFalse,
      );
      expect(
        RecentPresentations.isTemporaryPath('/home/user/deck_notes.pdf'),
        isFalse,
      );

      final dir = await Directory.systemTemp.createTemp('recent_filter_test_');
      addTearDown(() => dir.delete(recursive: true));
      final history = FileRecentPresentations(
        directoryProvider: () async => dir,
      );

      final valid1 = RecentPresentation(
        title: 'Aula Real',
        paths: [p.join(dir.path, 'aula.pdf')],
      );
      final temp1 = RecentPresentation(
        title: 'Temp Deck Slash',
        paths: ['/tmp/local_presenter/deck_temp1/slide1.png'],
      );
      final temp2 = RecentPresentation(
        title: 'Temp Deck Backslash',
        paths: [r'C:\Users\Temp\local_presenter\deck_temp2\slide1.png'],
      );
      final valid2 = RecentPresentation(
        title: 'Fotos',
        paths: [p.join(dir.path, 'foto1.png'), p.join(dir.path, 'foto2.png')],
      );

      await history.save([valid1, temp1, temp2, valid2]);

      final loaded = await history.load();
      expect(loaded, hasLength(2));
      expect(loaded[0].title, 'Aula Real');
      expect(loaded[1].title, 'Fotos');

      final file = File(p.join(dir.path, 'recent-presentations.json'));
      await file.writeAsString(
        jsonEncode([
          {
            'title': 'Direct Temp',
            'paths': ['/var/data/local_presenter/deck_corrupt/0.png'],
          },
          {
            'title': 'Still Valid',
            'paths': [p.join(dir.path, 'valid.pdf')],
          },
        ]),
      );
      final loadedDirect = await history.load();
      expect(loadedDirect, hasLength(1));
      expect(loadedDirect.first.title, 'Still Valid');
    },
  );

  test('whiteboard pages, backgrounds and resets across lifecycle', () async {
    final repo = PresentationRepositoryImpl(StepImporter());
    final host = fakes.WindowHost();
    final projection = ProjectionRepositoryImpl(repo, host);
    final sharing = fakes.Sharing();
    final vm = PresenterViewModel(repo, sharing, projection);
    addTearDown(() async {
      await vm.shutdown();
      host.dispose();
      sharing.dispose();
    });

    await vm.demo();
    expect(vm.snapshot.whiteboardPage, 0);
    expect(vm.snapshot.whiteboardPageCount, 1);
    expect(vm.snapshot.whiteboardBackground, WhiteboardBackground.plain);

    vm.toggleWhiteboard();
    expect(vm.snapshot.isWhiteboard, isTrue);
    expect(vm.snapshot.annotationFrame, whiteboardFrame);

    const markPage0 = SlideAnnotation(
      AnnotationTool.line,
      [(x: 0.1, y: 0.1), (x: 0.4, y: 0.4)],
    );
    vm.commitAnnotation(markPage0, vm.snapshot.revision);
    expect(vm.committedAnnotations, [markPage0]);

    vm.addWhiteboardPage();
    expect(vm.snapshot.whiteboardPage, 1);
    expect(vm.snapshot.whiteboardPageCount, 2);
    expect(vm.snapshot.annotationFrame, 'whiteboard:1');
    expect(isWhiteboardFrame(vm.snapshot.annotationFrame!), isTrue);
    expect(vm.committedAnnotations, isEmpty);

    vm.selectWhiteboardPage(0);
    expect(vm.snapshot.whiteboardPage, 0);
    expect(vm.committedAnnotations, [markPage0]);

    vm.setWhiteboardBackground(WhiteboardBackground.grid);
    expect(vm.snapshot.whiteboardBackground, WhiteboardBackground.grid);

    vm.end();
    expect(vm.snapshot.whiteboardPage, 0);
    expect(vm.snapshot.whiteboardPageCount, 1);
  });

  test('keepAnnotationsAcrossSteps shares or isolates annotations across steps', () async {
    final repo = PresentationRepositoryImpl(StepImporter());
    final host = fakes.WindowHost();
    final projection = ProjectionRepositoryImpl(repo, host);
    final sharing = fakes.Sharing();
    final vm = PresenterViewModel(repo, sharing, projection);
    addTearDown(() async {
      await vm.shutdown();
      host.dispose();
      sharing.dispose();
    });

    await vm.demo();
    expect(vm.keepAnnotationsAcrossSteps, isTrue);
    expect(vm.snapshot.annotationFrameFor(0, 0), 'a0.png');
    expect(vm.snapshot.annotationFrameFor(0, 1), 'a0.png');

    const mark = SlideAnnotation(
      AnnotationTool.line,
      [(x: 0.2, y: 0.2), (x: 0.7, y: 0.7)],
    );
    vm.commitAnnotation(mark, vm.snapshot.revision);
    vm.next();
    expect(vm.snapshot.stepIndex, 1);
    expect(vm.committedAnnotations, [mark]);

    vm.setKeepAnnotationsAcrossSteps(false);
    expect(vm.keepAnnotationsAcrossSteps, isFalse);
    expect(vm.snapshot.annotationFrameFor(0, 1), 'a1.png');
    expect(vm.committedAnnotations, isEmpty);
  });

  testWidgets('Whiteboard renders plain, grid, dots, lined and dark backgrounds', (
    tester,
  ) async {
    for (final bg in WhiteboardBackground.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(child: Whiteboard(background: bg)),
          ),
        ),
      );
      final coloredBox = tester.widget<ColoredBox>(
        find.descendant(
          of: find.byType(Whiteboard),
          matching: find.byType(ColoredBox),
        ),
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
    }
  });
}

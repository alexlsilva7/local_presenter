import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/data/repositories/presentation/presentation_repository_impl.dart';
import 'package:local_presenter/data/repositories/projection/projection_repository_impl.dart';
import 'package:local_presenter/data/repositories/settings/audience_download_preference.dart';
import 'package:local_presenter/data/repositories/viewer/viewer_repository.dart';
import 'package:local_presenter/data/services/server/audience_snapshot_message.dart';
import 'package:local_presenter/data/services/viewer/audience_snapshot_decoder.dart';
import 'package:local_presenter/data/services/viewer/viewer_web_platform_stub.dart';
import 'package:local_presenter/domain/entities/audience_navigation.dart';
import 'package:local_presenter/domain/entities/classroom_tools.dart';
import 'package:local_presenter/domain/entities/laser.dart';
import 'package:local_presenter/domain/entities/presentation.dart';
import 'package:local_presenter/domain/entities/slide_annotation.dart';
import 'package:local_presenter/domain/entities/viewer_snapshot.dart';
import 'package:local_presenter/ui/presenter/presenter_view_model.dart';
import 'package:local_presenter/ui/presenter/widgets/presenter_settings_dialog.dart';
import 'package:local_presenter/ui/viewer/viewer_view_model.dart';
import 'package:local_presenter/ui/viewer/widgets/viewer_message.dart';
import 'package:local_presenter/ui/viewer/widgets/viewer_notes_panel.dart';
import 'package:local_presenter/ui/viewer/widgets/viewer_slide.dart';
import 'package:local_presenter/ui/viewer/widgets/viewer_slide_area.dart';
import 'package:local_presenter/ui/viewer/widgets/viewer_slide_picker.dart';
import 'package:local_presenter/ui/viewer/widgets/viewer_slide_toolbar.dart';

import 'projection_test.dart' as fakes;

final Uint8List _png1x1 = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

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

  void emitSnapshot(ViewerSnapshot next) {
    snapshot = next;
    notifyListeners();
  }

  @override
  void dispose() {
    laser.dispose();
    annotations.dispose();
    classroom.dispose();
    super.dispose();
  }
}

ViewerSnapshot _sampleSnapshot({
  bool allowSlideDownload = true,
  AudienceNavigation navigation = AudienceNavigation.free,
  int slideIndex = 0,
}) => ViewerSnapshot(
  instance: 'inst_1',
  revision: 1,
  status: 'presenting',
  isBlack: false,
  slideIndex: slideIndex,
  title: 'Redes de Computadores',
  version: 'v1',
  navigation: navigation,
  allowSlideDownload: allowSlideDownload,
  slides: const [
    ViewerSlide(
      url: '/slides/v1/s0.png',
      title: 'Introdução',
      width: 1600,
      height: 900,
    ),
    ViewerSlide(
      url: '/slides/v1/s1.png',
      title: 'Camada de Rede',
      width: 1600,
      height: 900,
    ),
    ViewerSlide(
      url: '/slides/v1/s2.png',
      title: 'Transporte TCP',
      width: 1600,
      height: 900,
    ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('allowSlideDownload toggle and PresenterSettingsDialog', () {
    test(
      'encodes and decodes allowSlideDownload across AudienceSnapshotMessage and AudienceSnapshotDecoder',
      () async {
        const deck = Presentation(
          version: 'v_dl',
          title: 'Aula',
          directory: 'slides',
          slides: [
            Slide(
              fileName: 's0.png',
              path: 'slides/s0.png',
              width: 1600,
              height: 900,
              title: 'S0',
            ),
          ],
        );

        for (final allow in [true, false]) {
          final snap = PresentationSnapshot(
            instance: 'i1',
            revision: 1,
            status: PresentationStatus.presenting,
            slideIndex: 0,
            isBlack: false,
            allowSlideDownload: allow,
            presentation: deck,
          );
          final wire =
              jsonDecode(jsonEncode(AudienceSnapshotMessage.encode(snap)))
                  as Map<String, dynamic>;
          expect(wire['allowSlideDownload'], allow);
          final decoded = AudienceSnapshotDecoder.decode(wire);
          expect(decoded.allowSlideDownload, allow);
        }

        // Also verify file persistence of AudienceDownloadPreference.
        final dir = await Directory.systemTemp.createTemp('lp_dl_pref_file_');
        addTearDown(() => dir.delete(recursive: true));
        final pref = AudienceDownloadPreference(
          directoryProvider: () async => dir,
        );
        expect(await pref.load(), isTrue);
        await pref.save(false);
        expect(await pref.load(), isFalse);
        await pref.save(true);
        expect(await pref.load(), isTrue);
      },
    );

    testWidgets(
      'ViewerSlideToolbar shows download button only when enabled and PresenterSettingsDialog persists toggle',
      (tester) async {
        final pref = _MemoryDownloadPreference();
        final repo = PresentationRepositoryImpl(fakes.Importer());
        final host = fakes.WindowHost();
        final sharing = fakes.Sharing();
        final vm = PresenterViewModel(
          repo,
          sharing,
          ProjectionRepositoryImpl(repo, host),
          audienceDownloadPreference: pref,
        );
        await vm.initialize();
        expect(vm.allowSlideDownload, isTrue);

        // Toggle switch inside PresenterSettingsDialog > Alunos tab.
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PresenterSettingsDialog(
                viewModel: vm,
                initialSection: SettingsSection.audience,
                onStopSharing: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final switchFinder = find.widgetWithText(
          SwitchListTile,
          'Permitir que alunos baixem o slide atual com anotações',
        );
        expect(switchFinder, findsOneWidget);
        expect(tester.widget<SwitchListTile>(switchFinder).value, isTrue);

        await tester.ensureVisible(switchFinder);
        await tester.pumpAndSettle();
        await tester.tap(switchFinder);
        await tester.pumpAndSettle();
        expect(vm.allowSlideDownload, isFalse);
        expect(pref.value, isFalse);
        await tester.pumpWidget(const SizedBox.shrink());
        await vm.shutdown();
        host.dispose();
        sharing.dispose();

        // ViewerSlideToolbar hides download button when onDownloadSlide is null, shows when non-null.
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ViewerSlideToolbar(
                positionLabel: 'Slide 1 de 1',
                slideNumber: 1,
                slideCount: 1,
                fullscreen: false,
                vertical: false,
                onFullscreen: () {},
                connected: true,
                onDownloadSlide: null,
              ),
            ),
          ),
        );
        expect(
          find.byTooltip('Salvar slide com anotações (PNG)'),
          findsNothing,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ViewerSlideToolbar(
                positionLabel: 'Slide 1 de 1',
                slideNumber: 1,
                slideCount: 1,
                fullscreen: false,
                vertical: false,
                onFullscreen: () {},
                connected: true,
                onDownloadSlide: () {},
              ),
            ),
          ),
        );
        expect(
          find.byTooltip('Salvar slide com anotações (PNG)'),
          findsOneWidget,
        );

        // Also verify ViewerSlideArea respects allowDownload: false vs true.
        final laser = ValueNotifier<LaserMark?>(null);
        addTearDown(laser.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ViewerSlideArea(
                snapshot: _sampleSnapshot(allowSlideDownload: false),
                laser: laser,
                fullscreen: false,
                onFullscreen: () {},
                allowDownload: false,
                onDownloadBytes: (_, _, _) {},
              ),
            ),
          ),
        );
        expect(
          find.byTooltip('Salvar slide com anotações (PNG)'),
          findsNothing,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ViewerSlideArea(
                snapshot: _sampleSnapshot(allowSlideDownload: true),
                laser: laser,
                fullscreen: false,
                onFullscreen: () {},
                allowDownload: true,
                onDownloadBytes: (_, _, _) {},
              ),
            ),
          ),
        );
        expect(
          find.byTooltip('Salvar slide com anotações (PNG)'),
          findsOneWidget,
        );
      },
    );
  });

  group('Favorites persistence and ViewerSlidePicker Favoritos filter', () {
    testWidgets(
      'toggleFavorite persists to InMemoryViewerWebPlatform and ViewerSlidePicker filters by Favoritos',
      (tester) async {
        final platform = InMemoryViewerWebPlatform();
        final repo = _FakeViewerRepository(_sampleSnapshot());
        final vm = ViewerViewModel(repo, platform: platform);
        addTearDown(() {
          vm.dispose();
          repo.dispose();
        });

        expect(vm.favoriteSlides, isEmpty);
        vm.toggleFavorite(1);
        expect(vm.isFavorite(1), isTrue);
        expect(platform.storage.values.any((v) => v == '[1]'), isTrue);

        // New ViewerViewModel using same platform restores favorites from localStorage.
        final repo2 = _FakeViewerRepository(_sampleSnapshot());
        final vm2 = ViewerViewModel(repo2, platform: platform);
        addTearDown(() {
          vm2.dispose();
          repo2.dispose();
        });
        expect(vm2.isFavorite(1), isTrue);
        expect(vm2.isFavorite(0), isFalse);

        // Pump ViewerSlidePicker and verify 'Favoritos (1)' chip filters the grid.
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ViewerSlidePicker(viewModel: vm2),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('1. Introdução'), findsOneWidget);
        expect(find.text('2. Camada de Rede'), findsOneWidget);
        expect(find.text('3. Transporte TCP'), findsOneWidget);

        await tester.tap(find.text('Favoritos (1)'));
        await tester.pumpAndSettle();

        expect(find.text('1. Introdução'), findsNothing);
        expect(find.text('2. Camada de Rede'), findsOneWidget);
        expect(find.text('3. Transporte TCP'), findsNothing);

        // Unfavorite while filtered -> shows empty favorites message.
        await tester.tap(find.byTooltip('Remover dos favoritos'));
        await tester.pumpAndSettle();
        expect(find.text('Nenhum slide marcado como favorito.'), findsOneWidget);
        expect(find.text('Favoritos (0)'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });

  group('Local student notes persistence and .md / .txt export', () {
    testWidgets(
      'ViewerViewModel persists notes, ViewerNotesPanel edits and exports, and ViewerMessage exports at class end',
      (tester) async {
        final platform = InMemoryViewerWebPlatform();
        final repo = _FakeViewerRepository(_sampleSnapshot());
        final vm = ViewerViewModel(repo, platform: platform);
        addTearDown(() {
          vm.dispose();
          repo.dispose();
        });

        vm.toggleFavorite(0);

        // Edit notes through ViewerNotesPanel.
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ListenableBuilder(
                listenable: vm,
                builder: (context, _) => ViewerNotesPanel(
                  slideNumber: 1,
                  slideTitle: 'Introdução',
                  note: vm.noteForSlide(0),
                  hasAnyNotes: vm.hasAnyNotes,
                  onChanged: (value) => vm.setNoteForSlide(0, value),
                  onExportMarkdown: () => vm.exportNotes(markdown: true),
                  onExportText: () => vm.exportNotes(markdown: false),
                  onClose: () {},
                ),
              ),
            ),
          ),
        );

        await tester.enterText(
          find.byType(TextField),
          'Revisar modelo OSI na prova',
        );
        await tester.pumpAndSettle();
        expect(vm.noteForSlide(0), 'Revisar modelo OSI na prova');
        expect(vm.hasNote(0), isTrue);
        expect(vm.hasAnyNotes, isTrue);

        // Reload in a fresh ViewerViewModel -> persisted via InMemoryViewerWebPlatform.
        final repoRestored = _FakeViewerRepository(_sampleSnapshot());
        final vmRestored = ViewerViewModel(repoRestored, platform: platform);
        addTearDown(() {
          vmRestored.dispose();
          repoRestored.dispose();
        });
        expect(vmRestored.noteForSlide(0), 'Revisar modelo OSI na prova');

        // Export Markdown & Text via ViewerNotesPanel popup menu.
        await tester.tap(find.byTooltip('Exportar anotações'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Exportar como Markdown (.md)'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Exportar anotações'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Exportar como texto (.txt)'));
        await tester.pumpAndSettle();

        expect(platform.downloads.length, 2);
        expect(platform.downloads[0].fileName, 'anotacoes-redes-de-computadores.md');
        expect(platform.downloads[0].mimeType, 'text/markdown;charset=utf-8');
        final mdContent = utf8.decode(platform.downloads[0].bytes);
        expect(mdContent, contains('# Anotações — Redes de Computadores'));
        expect(mdContent, contains('## Slide 1: Introdução ★'));
        expect(mdContent, contains('Revisar modelo OSI na prova'));

        expect(
          platform.downloads[1].fileName,
          'anotacoes-redes-de-computadores.txt',
        );
        expect(platform.downloads[1].mimeType, 'text/plain;charset=utf-8');
        final txtContent = utf8.decode(platform.downloads[1].bytes);
        expect(txtContent, contains('Slide 1: Introdução ★'));
        expect(txtContent, contains('Revisar modelo OSI na prova'));

        // Export via ViewerMessage at the end of class.
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ViewerMessage(
                ended: true,
                connected: true,
                hasAnyNotes: vm.hasAnyNotes,
                onExportMarkdown: () => vm.exportNotes(markdown: true),
                onExportText: () => vm.exportNotes(markdown: false),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Exportar minhas anotações (.md)'));
        await tester.pump();
        await tester.tap(find.text('Exportar (.txt)'));
        await tester.pump();

        expect(platform.downloads.length, 4);
        expect(platform.downloads[2].fileName, endsWith('.md'));
        expect(platform.downloads[3].fileName, endsWith('.txt'));

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });

  group('Accessibility of text annotations in ViewerSlideImage', () {
    testWidgets(
      'ViewerSlideImage exposes AnnotationTool.text marks in semantics tree on regular slides and whiteboard',
      (tester) async {
        HttpOverrides.global = null;
        final pngBytes = _png1x1;
        final server = (await tester.runAsync(
          () => HttpServer.bind(InternetAddress.loopbackIPv4, 0),
        ))!;
        addTearDown(() => server.close(force: true));
        server.listen((req) async {
          req.response.headers.contentType = ContentType('image', 'png');
          req.response.add(pngBytes);
          await req.response.close();
        });

        final slideUrl = 'http://127.0.0.1:${server.port}/slides/v1/s0.png';
        final laser = ValueNotifier<LaserMark?>(null);
        final annotations = ValueNotifier<Map<String, List<SlideAnnotation>>>({
          slideUrl: const [
            SlideAnnotation(
              AnnotationTool.text,
              [(x: 0.2, y: 0.3)],
              text: 'Fórmula de Shannon',
            ),
          ],
          'whiteboard:1': const [
            SlideAnnotation(
              AnnotationTool.text,
              [(x: 0.25, y: 0.4)],
              text: 'Exemplo no quadro',
            ),
          ],
        });
        addTearDown(() {
          laser.dispose();
          annotations.dispose();
        });

        final semanticsHandle = tester.ensureSemantics();
        try {

        // 1. Regular slide with text annotation.
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 800,
                height: 450,
                child: ViewerSlideImage(
                  snapshot: ViewerSnapshot(
                    instance: 'i_a11y',
                    revision: 1,
                    status: 'presenting',
                    isBlack: false,
                    slideIndex: 0,
                    title: 'Aula',
                    version: 'v1',
                    slides: [
                      ViewerSlide(
                        url: slideUrl,
                        title: 'Teorema',
                        width: 1600,
                        height: 900,
                      ),
                    ],
                  ),
                  laser: laser,
                  annotations: annotations,
                  showLaser: true,
                ),
              ),
            ),
          ),
        );
        // Allow NetworkImage HTTP fetch & decode outside fakeAsync.
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();

        final slideTextFinder = find.bySemanticsLabel(
          RegExp(r'Anotação de texto: Fórmula de Shannon'),
        );
        expect(slideTextFinder, findsOneWidget);
        expect(
          tester.getSemantics(slideTextFinder).label,
          'Anotação de texto: Fórmula de Shannon',
        );
        expect(
          find.bySemanticsLabel(RegExp(r'^Slide 1 de 1: Teorema$')),
          findsOneWidget,
        );

        // 2. Whiteboard page 1 with text annotation.
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 800,
                height: 450,
                child: ViewerSlideImage(
                  snapshot: const ViewerSnapshot(
                    instance: 'i_a11y',
                    revision: 2,
                    status: 'presenting',
                    isBlack: false,
                    isWhiteboard: true,
                    whiteboardPage: 1,
                    whiteboardPageCount: 2,
                    slideIndex: 0,
                    title: 'Aula',
                    version: 'v1',
                    slides: [],
                  ),
                  laser: laser,
                  annotations: annotations,
                  showLaser: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final wbTextFinder = find.bySemanticsLabel(
          RegExp(r'Anotação de texto: Exemplo no quadro'),
        );
        expect(wbTextFinder, findsOneWidget);
        expect(
          tester.getSemantics(wbTextFinder).label,
          'Anotação de texto: Exemplo no quadro',
        );
        expect(find.bySemanticsLabel('Quadro branco'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        } finally {
          semanticsHandle.dispose();
        }
      },
    );
  });
}

class _MemoryDownloadPreference extends AudienceDownloadPreference {
  bool value = true;

  @override
  Future<bool> load() async => value;

  @override
  Future<void> save(bool allow) async {
    value = allow;
  }
}

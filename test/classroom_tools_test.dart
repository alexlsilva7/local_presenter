import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/core/ui/app_theme.dart';
import 'package:local_presenter/data/repositories/presentation/classroom_tools.dart';
import 'package:local_presenter/data/repositories/presentation/presentation_repository_impl.dart';
import 'package:local_presenter/data/repositories/projection/projection_repository_impl.dart';
import 'package:local_presenter/data/services/import/slide_import_service.dart';
import 'package:local_presenter/data/services/server/audience_snapshot_message.dart';
import 'package:local_presenter/data/services/server/lan_server_service.dart';
import 'package:local_presenter/data/services/viewer/audience_snapshot_decoder.dart';
import 'package:local_presenter/domain/entities/classroom_tools.dart';
import 'package:local_presenter/domain/entities/presentation.dart';
import 'package:local_presenter/domain/entities/recent_presentation.dart';
import 'package:local_presenter/ui/presenter/presenter_view.dart';
import 'package:local_presenter/ui/presenter/presenter_view_model.dart';
import 'package:local_presenter/ui/presenter/widgets/import_panel.dart';
import 'package:local_presenter/ui/projection/widgets/projection_poll_overlay.dart';
import 'package:local_presenter/ui/projection/widgets/projection_timer_overlay.dart';
import 'package:local_presenter/ui/viewer/widgets/viewer_poll_overlay.dart';
import 'package:local_presenter/ui/viewer/widgets/viewer_snippet_overlay.dart';
import 'package:local_presenter/ui/viewer/widgets/viewer_timer_overlay.dart';

import 'projection_test.dart' as fakes;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  group('Feature 6: Whiteboard-only mode (Apresentação sem arquivo)', () {
    test(
      'startWhiteboard creates empty-slides whiteboard presentation and encodes/decodes safely',
      () async {
        final repo = PresentationRepositoryImpl(SlideImportService());
        addTearDown(repo.close);

        repo.startWhiteboard();
        final snapshot = repo.snapshot;
        expect(snapshot.presentation, isNotNull);
        expect(snapshot.presentation!.slides, isEmpty);
        expect(snapshot.isWhiteboardOnly, isTrue);
        expect(snapshot.isWhiteboard, isTrue);
        expect(snapshot.status, PresentationStatus.local);
        expect(snapshot.positionLabel, 'Quadro branco');
        expect(snapshot.currentSlide, isNull);
        expect(snapshot.currentFrame, isNull);

        // toggleWhiteboard keeps whiteboard active when there are no slides.
        repo.toggleWhiteboard();
        expect(repo.snapshot.isWhiteboard, isTrue);
        expect(repo.snapshot.isWhiteboardOnly, isTrue);

        // Start presenting to audience and verify AudienceSnapshotMessage encode + decode.
        repo.start();
        expect(repo.audienceSnapshot.status, PresentationStatus.presenting);
        expect(repo.audienceSnapshot.isWhiteboardOnly, isTrue);
        expect(repo.audienceSnapshot.isWhiteboard, isTrue);

        final encoded = AudienceSnapshotMessage.encode(repo.audienceSnapshot);
        final decoded = AudienceSnapshotDecoder.decode(encoded);
        expect(decoded.isWhiteboard, isTrue);
        expect(decoded.slides, isEmpty);
        expect(decoded.status, 'presenting');
        expect(decoded.title, 'Quadro branco');
      },
    );

    testWidgets(
      'ImportPanel renders "Abrir quadro branco" with empty recents and with recents',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 860);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var openCount = 0;

        // 1. Empty recents (first-launch layout).
        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(),
            home: Scaffold(
              body: ImportPanel(
                recents: const [],
                busy: false,
                progress: const ImportProgress(0, 0),
                ended: false,
                onChoose: () {},
                onDemo: () {},
                onPaths: (_) {},
                onCancel: () {},
                onOpenRecent: (_) {},
                onRemoveRecent: (_) {},
                onOpenWhiteboard: () => openCount++,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final buttonEmpty = find.text('Abrir quadro branco');
        expect(buttonEmpty, findsOneWidget);
        await tester.tap(buttonEmpty);
        await tester.pump();
        expect(openCount, 1);

        // 2. With recents (compact layout).
        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(),
            home: Scaffold(
              body: ImportPanel(
                recents: [
                  RecentPresentation(
                    title: 'Aula 01',
                    paths: const ['C:/aulas/aula01.pptx'],
                  ),
                ],
                busy: false,
                progress: const ImportProgress(0, 0),
                ended: false,
                onChoose: () {},
                onDemo: () {},
                onPaths: (_) {},
                onCancel: () {},
                onOpenRecent: (_) {},
                onRemoveRecent: (_) {},
                onOpenWhiteboard: () => openCount++,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final buttonWithRecents = find.text('Abrir quadro branco');
        expect(buttonWithRecents, findsOneWidget);
        await tester.tap(buttonWithRecents);
        await tester.pump();
        expect(openCount, 2);
      },
    );

    testWidgets(
      'PresenterViewModel.openWhiteboard enters LivePanel cleanly with empty slides',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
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

        vm.openWhiteboard();
        expect(vm.panel, PresenterPanel.live);
        expect(vm.isWhiteboardOnly, isTrue);
        expect(vm.canToggleWhiteboard, isFalse);
        expect(vm.snapshot.presentation?.slides, isEmpty);

        // Guarded actions in whiteboard-only mode.
        vm.toggleWhiteboard();
        expect(vm.snapshot.isWhiteboard, isTrue);
        vm.openReorder();
        expect(vm.panel, PresenterPanel.live);

        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(),
            home: PresenterView(viewModel: vm),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Quadro branco'), findsWidgets);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await vm.shutdown();
        host.dispose();
        sharing.dispose();
      },
    );
  });

  group('Feature 2: Mural rápido de Links e Trechos', () {
    test('extractSafeHttpUrl accepts safe http/https/www and rejects unsafe schemes', () {
      expect(
        extractSafeHttpUrl('https://flutter.dev/docs'),
        'https://flutter.dev/docs',
      );
      expect(
        extractSafeHttpUrl('http://example.com/aula?id=1'),
        'http://example.com/aula?id=1',
      );
      expect(
        extractSafeHttpUrl('www.example.com/guia'),
        'https://www.example.com/guia',
      );
      expect(
        extractSafeHttpUrl('Leia o material em https://dart.dev/guides, ok?'),
        'https://dart.dev/guides',
      );
      expect(
        extractSafeHttpUrl('Veja www.ufmg.br/noticias.'),
        'https://www.ufmg.br/noticias',
      );

      // Reject unsafe schemes.
      expect(extractSafeHttpUrl('javascript:alert(1)'), isNull);
      expect(extractSafeHttpUrl('JAVASCRIPT:alert(1)'), isNull);
      expect(extractSafeHttpUrl('data:text/html,<script>alert(1)</script>'), isNull);
      expect(extractSafeHttpUrl('file:///C:/Windows/System32'), isNull);
      expect(extractSafeHttpUrl('Apenas texto sem link'), isNull);
      expect(extractSafeHttpUrl('   '), isNull);
    });

    test('ClassroomTools.sendSnippet prepends newest-first, ignores blank, supports remove/clear and resets on end()', () async {
      final repo = PresentationRepositoryImpl(fakes.Importer());
      addTearDown(repo.close);

      await repo.loadDemo((_) {}, presentLocally: true);
      final classroom = repo.classroom;

      expect(classroom.sendSnippet('   \n\t '), isNull);
      expect(classroom.snippets, isEmpty);

      final first = classroom.sendSnippet('Primeiro trecho');
      final second = classroom.sendSnippet('https://example.org/exercicios');
      expect(first, isNotNull);
      expect(second, isNotNull);
      expect(first!.isLink, isFalse);
      expect(second!.isLink, isTrue);
      expect(second.url, 'https://example.org/exercicios');

      // Newest first.
      expect(classroom.snippets.map((s) => s.id).toList(), [
        second.id,
        first.id,
      ]);

      // Remove single snippet.
      classroom.removeSnippet(first.id);
      expect(classroom.snippets.map((s) => s.id).toList(), [second.id]);

      // Clear all snippets.
      classroom.clearSnippets();
      expect(classroom.snippets, isEmpty);

      // Resets on repo.end().
      classroom.sendSnippet('Outro trecho');
      expect(classroom.snippets, hasLength(1));
      repo.end();
      expect(classroom.snippets, isEmpty);
    });

    testWidgets(
      'ViewerSnippetToast renders Copiar + Abrir link for URLs and only Copiar for plain text',
      (tester) async {
        String? openedUrl;
        var dismissed = false;

        final linkSnippet = SharedSnippet(
          id: 's1',
          content: 'Confira https://flutter.dev',
          url: 'https://flutter.dev',
          createdAtMs: 1000,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(),
            home: Scaffold(
              body: ViewerSnippetToast(
                snippet: linkSnippet,
                onDismiss: () => dismissed = true,
                onOpenUrl: (url) => openedUrl = url,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Copiar'), findsOneWidget);
        expect(find.text('Abrir link'), findsOneWidget);
        await tester.tap(find.text('Abrir link'));
        await tester.pump();
        expect(openedUrl, 'https://flutter.dev');

        await tester.tap(find.byTooltip('Dispensar'));
        await tester.pump();
        expect(dismissed, isTrue);

        // Plain text snippet: only "Copiar", no "Abrir link".
        final textSnippet = const SharedSnippet(
          id: 's2',
          content: 'Código da sala: 1234',
          createdAtMs: 2000,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(),
            home: Scaffold(
              body: ViewerSnippetToast(
                snippet: textSnippet,
                onDismiss: () {},
                onOpenUrl: (url) => openedUrl = url,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Copiar'), findsOneWidget);
        expect(find.text('Abrir link'), findsNothing);
      },
    );

    testWidgets('ViewerSnippetHistoryDialog lists lesson history and empty state', (
      tester,
    ) async {
      // Empty state.
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: const Scaffold(body: ViewerSnippetHistoryDialog(snippets: [])),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Mural da aula'), findsOneWidget);
      expect(
        find.text('Nenhum link ou trecho enviado ainda.'),
        findsOneWidget,
      );

      // Populated history.
      String? openedUrl;
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Scaffold(
            body: ViewerSnippetHistoryDialog(
              snippets: const [
                SharedSnippet(
                  id: 's2',
                  content: 'https://dart.dev',
                  url: 'https://dart.dev',
                  createdAtMs: 2000,
                ),
                SharedSnippet(
                  id: 's1',
                  content: 'Enunciado da questão 3',
                  createdAtMs: 1000,
                ),
              ],
              onOpenUrl: (url) => openedUrl = url,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('https://dart.dev'), findsOneWidget);
      expect(find.text('Enunciado da questão 3'), findsOneWidget);
      expect(find.text('Copiar'), findsNWidgets(2));
      expect(find.text('Abrir link'), findsOneWidget);

      await tester.tap(find.text('Abrir link'));
      await tester.pump();
      expect(openedUrl, 'https://dart.dev');
    });
  });

  group('Feature 3: Temporizador sincronizado', () {
    test(
      'ActivityTimer clock-skew-safe JSON serialization, pause/resume, +1 min, displayMode, formattedRemaining, auto-finish',
      () async {
        // Clock-skew-safe JSON serialization.
        const fixedStart = 1_700_000_000_000;
        const timer = ActivityTimer(
          id: 't1',
          title: 'Exercício em dupla',
          totalSeconds: 300,
          remainingMs: 300_000,
          status: TimerStatus.running,
          displayMode: TimerDisplayMode.corner,
          soundEnabled: true,
          syncedAtMs: fixedStart,
          revision: 1,
        );

        // 45 seconds elapsed at encode time -> remainingMs encoded as 255_000.
        final encoded = timer.toJson(nowMs: fixedStart + 45_000);
        expect(encoded['remainingMs'], 255_000);
        expect(encoded['status'], 'running');
        expect(timer.formattedRemaining(fixedStart + 45_000), '04:15');
        expect(timer.formattedRemaining(fixedStart + 300_000), '00:00');

        // Decoding anchors syncedAtMs to local receive time without relying on sender's clock.
        final decoded = ActivityTimer.fromJson(encoded);
        expect(decoded, isNotNull);
        expect(decoded!.remainingMs, 255_000);
        expect(decoded.title, 'Exercício em dupla');
        expect(decoded.displayMode, TimerDisplayMode.corner);

        // ClassroomTools timer controls: start, pause, resume, +1 min, displayMode.
        final tools = ClassroomTools();
        addTearDown(tools.dispose);

        tools.startTimer(
          duration: const Duration(minutes: 2),
          title: 'Intervalo',
          displayMode: TimerDisplayMode.corner,
          soundEnabled: true,
        );
        expect(tools.timer?.status, TimerStatus.running);
        expect(tools.timer?.displayMode, TimerDisplayMode.corner);

        tools.pauseTimer();
        expect(tools.timer?.status, TimerStatus.paused);
        final pausedRemaining = tools.timer!.remainingMs;

        tools.addTimerTime(const Duration(minutes: 1));
        expect(tools.timer!.remainingMs, pausedRemaining + 60_000);
        expect(tools.timer!.totalSeconds, greaterThanOrEqualTo(180));

        tools.setTimerDisplayMode(TimerDisplayMode.fullscreen);
        expect(tools.timer?.displayMode, TimerDisplayMode.fullscreen);

        tools.resumeTimer();
        expect(tools.timer?.status, TimerStatus.running);

        // Automatic finish transition and onTimerFinished callback.
        final finishedCompleter = Completer<void>();
        var finishCalls = 0;
        tools.onTimerFinished = () {
          finishCalls++;
          if (!finishedCompleter.isCompleted) finishedCompleter.complete();
        };
        tools.startTimer(
          duration: const Duration(milliseconds: 60),
          title: 'Rápido',
          soundEnabled: true,
        );
        await finishedCompleter.future.timeout(const Duration(seconds: 2));
        expect(finishCalls, 1);
        expect(tools.timer?.status, TimerStatus.finished);
        expect(tools.timer?.remainingMs, 0);
        expect(tools.timer?.formattedRemaining(), '00:00');
      },
    );

    testWidgets(
      'ProjectionTimerOverlay renders corner, fullscreen, paused and finished without pending timers',
      (tester) async {
        final nowMs = DateTime.now().millisecondsSinceEpoch;

        // Corner + paused (no periodic ticker active).
        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(dark: true),
            home: Scaffold(
              body: ProjectionTimerOverlay(
                timer: ActivityTimer(
                  id: 'p1',
                  title: 'Atividade 1',
                  totalSeconds: 120,
                  remainingMs: 75_000,
                  status: TimerStatus.paused,
                  displayMode: TimerDisplayMode.corner,
                  soundEnabled: true,
                  syncedAtMs: nowMs,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Atividade 1'), findsOneWidget);
        expect(find.text('01:15'), findsOneWidget);
        expect(find.text('Pausado'), findsOneWidget);

        // Fullscreen + finished.
        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(dark: true),
            home: Scaffold(
              body: ProjectionTimerOverlay(
                timer: ActivityTimer(
                  id: 'p2',
                  title: 'Intervalo',
                  totalSeconds: 300,
                  remainingMs: 0,
                  status: TimerStatus.finished,
                  displayMode: TimerDisplayMode.fullscreen,
                  soundEnabled: true,
                  syncedAtMs: nowMs,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Intervalo'), findsOneWidget);
        expect(find.text('00:00'), findsOneWidget);
        expect(find.text('Tempo encerrado'), findsOneWidget);

        // Running timer disposes cleanly when removed.
        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(dark: true),
            home: Scaffold(
              body: ProjectionTimerOverlay(
                timer: ActivityTimer(
                  id: 'p3',
                  title: 'Em andamento',
                  totalSeconds: 60,
                  remainingMs: 60_000,
                  status: TimerStatus.running,
                  displayMode: TimerDisplayMode.corner,
                  soundEnabled: true,
                  syncedAtMs: nowMs,
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Em andamento'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'ViewerTimerOverlay renders synced countdown and fires onFinished once when expired with soundEnabled',
      (tester) async {
        var chimeCount = 0;
        final nowMs = DateTime.now().millisecondsSinceEpoch;

        // Start running in fullscreen mode.
        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(dark: true),
            home: Scaffold(
              body: ViewerTimerOverlay(
                timer: ActivityTimer(
                  id: 'vt1',
                  title: 'Desafio',
                  totalSeconds: 60,
                  remainingMs: 30_000,
                  status: TimerStatus.running,
                  displayMode: TimerDisplayMode.fullscreen,
                  soundEnabled: true,
                  syncedAtMs: nowMs,
                  revision: 1,
                ),
                onFinished: () => chimeCount++,
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Desafio'), findsOneWidget);
        expect(find.text('00:30'), findsOneWidget);
        expect(find.text('Minimizar'), findsOneWidget);
        expect(chimeCount, 0);

        // Transition to finished -> fires onFinished exactly once.
        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(dark: true),
            home: Scaffold(
              body: ViewerTimerOverlay(
                timer: ActivityTimer(
                  id: 'vt1',
                  title: 'Desafio',
                  totalSeconds: 60,
                  remainingMs: 0,
                  status: TimerStatus.finished,
                  displayMode: TimerDisplayMode.fullscreen,
                  soundEnabled: true,
                  syncedAtMs: nowMs + 30_000,
                  revision: 2,
                ),
                onFinished: () => chimeCount++,
              ),
            ),
          ),
        );
        await tester.pump();
        expect(chimeCount, 1);
        expect(find.text('Tempo esgotado!'), findsOneWidget);

        // Another update with same finished timer ID does not fire chime again.
        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(dark: true),
            home: Scaffold(
              body: ViewerTimerOverlay(
                timer: ActivityTimer(
                  id: 'vt1',
                  title: 'Desafio',
                  totalSeconds: 60,
                  remainingMs: 0,
                  status: TimerStatus.finished,
                  displayMode: TimerDisplayMode.corner,
                  soundEnabled: true,
                  syncedAtMs: nowMs + 31_000,
                  revision: 3,
                ),
                onFinished: () => chimeCount++,
              ),
            ),
          ),
        );
        await tester.pump();
        expect(chimeCount, 1);
      },
    );
  });

  group('Feature 4: Enquete relâmpago anônima (Pulso da turma)', () {
    test(
      'PollPreset templates, 1 vote per voterId per pollId, closePoll rejects votes, togglePollProjection',
      () {
        final tools = ClassroomTools();
        addTearDown(tools.dispose);

        // Verify all 3 presets.
        for (final preset in [
          PollPreset.yesNo,
          PollPreset.abcd,
          PollPreset.pulse,
        ]) {
          tools.startPoll(preset);
          final poll = tools.poll!;
          expect(poll.preset, preset);
          expect(poll.question, preset.defaultQuestion);
          expect(poll.options, preset.options);
          expect(poll.counts, List.filled(preset.options.length, 0));
          expect(poll.isOpen, isTrue);
          expect(poll.showResultsOnProjection, isFalse);
        }

        // Start a fresh yesNo poll with custom question.
        tools.startPoll(PollPreset.yesNo, question: 'Podemos avançar?');
        final pollId = tools.poll!.id;
        expect(tools.poll!.question, 'Podemos avançar?');

        // First vote succeeds.
        expect(
          tools.recordVote(pollId: pollId, optionIndex: 0, voterId: 'voter-a'),
          isTrue,
        );
        expect(tools.poll!.counts, [1, 0]);
        expect(tools.poll!.totalVotes, 1);

        // Duplicate vote from same voterId is rejected and does not increment.
        expect(
          tools.recordVote(pollId: pollId, optionIndex: 1, voterId: 'voter-a'),
          isFalse,
        );
        expect(tools.poll!.counts, [1, 0]);

        // Different voter succeeds.
        expect(
          tools.recordVote(pollId: pollId, optionIndex: 1, voterId: 'voter-b'),
          isTrue,
        );
        expect(tools.poll!.counts, [1, 1]);

        // Invalid pollId or optionIndex rejected.
        expect(
          tools.recordVote(pollId: 'other', optionIndex: 0, voterId: 'voter-c'),
          isFalse,
        );
        expect(
          tools.recordVote(pollId: pollId, optionIndex: 9, voterId: 'voter-c'),
          isFalse,
        );

        // togglePollProjection toggles visibility.
        expect(tools.poll!.showResultsOnProjection, isFalse);
        tools.togglePollProjection();
        expect(tools.poll!.showResultsOnProjection, isTrue);
        tools.togglePollProjection();
        expect(tools.poll!.showResultsOnProjection, isFalse);

        // closePoll rejects subsequent votes.
        tools.closePoll();
        expect(tools.poll!.isOpen, isFalse);
        expect(
          tools.recordVote(pollId: pollId, optionIndex: 0, voterId: 'voter-c'),
          isFalse,
        );
        expect(tools.poll!.counts, [1, 1]);
      },
    );

    test(
      'LanServerService WS broadcasts classroom updates, accepts 1 poll_vote per voterId, and blocks slide control',
      () async {
        final dir = await Directory.systemTemp.createTemp('classroom_ws_');
        final file = await File('${dir.path}/slide.png').writeAsBytes([1, 2, 3]);
        final deck = Presentation(
          version: 'v-class',
          title: 'Aula Interativa',
          directory: dir.path,
          slides: [
            Slide(
              fileName: '0.png',
              path: file.path,
              width: 100,
              height: 100,
              title: 'Slide 1',
            ),
            Slide(
              fileName: '1.png',
              path: file.path,
              width: 100,
              height: 100,
              title: 'Slide 2',
            ),
          ],
        );
        final repo = PresentationRepositoryImpl(
          _FixedDeckImporter(deck),
        );
        final server = LanServerService(
          repo,
          loadViewer: () async => {'flutter_bootstrap.js': Uint8List(0)},
        );
        addTearDown(() async {
          await server.stop();
          server.dispose();
          await repo.close();
          await dir.delete(recursive: true);
        });

        await repo.loadDemo((_) {});
        repo.start();
        await server.start(preferredPort: 0);

        final wsUrl = 'ws://127.0.0.1:${server.port}/ws';
        final s1 = await WebSocket.connect(wsUrl);
        final s2 = await WebSocket.connect(wsUrl);
        final iter1 = StreamIterator<dynamic>(s1);
        final iter2 = StreamIterator<dynamic>(s2);
        addTearDown(() async {
          await iter1.cancel();
          await iter2.cancel();
          await s1.close();
          await s2.close();
        });

        Future<Map<String, dynamic>> nextMsg(StreamIterator<dynamic> it) async {
          expect(
            await it.moveNext().timeout(const Duration(seconds: 5)),
            isTrue,
          );
          return jsonDecode(it.current as String) as Map<String, dynamic>;
        }

        // Initial snapshots include classroom payload.
        final init1 = await nextMsg(iter1);
        final init2 = await nextMsg(iter2);
        expect(init1['classroom'], isA<Map<String, dynamic>>());
        expect(init2['classroom'], isA<Map<String, dynamic>>());

        // 1. Live snippet broadcast.
        repo.classroom.sendSnippet('https://flutter.dev');
        final snip1 = await nextMsg(iter1);
        final snip2 = await nextMsg(iter2);
        expect(snip1['type'], 'classroom');
        expect(
          ClassroomSnapshot.fromJson(snip1['classroom']).snippets.first.url,
          'https://flutter.dev',
        );
        expect(
          ClassroomSnapshot.fromJson(snip2['classroom']).snippets.first.url,
          'https://flutter.dev',
        );

        // 2. Live timer broadcast.
        repo.classroom.startTimer(
          duration: const Duration(minutes: 5),
          title: 'Exercício',
        );
        final timer1 = await nextMsg(iter1);
        final timer2 = await nextMsg(iter2);
        expect(timer1['type'], 'classroom');
        expect(
          ClassroomSnapshot.fromJson(timer1['classroom']).timer?.title,
          'Exercício',
        );
        expect(
          ClassroomSnapshot.fromJson(timer2['classroom']).timer?.title,
          'Exercício',
        );

        // 3. Live poll broadcast + WebSocket poll_vote from student.
        repo.classroom.startPoll(PollPreset.pulse);
        final pollMsg1 = await nextMsg(iter1);
        final pollMsg2 = await nextMsg(iter2);
        final poll = ClassroomSnapshot.fromJson(pollMsg1['classroom']).poll!;
        expect(ClassroomSnapshot.fromJson(pollMsg2['classroom']).poll?.id, poll.id);

        // Student 1 votes option 0.
        s1.add(
          jsonEncode({
            'protocolVersion': 1,
            'type': 'poll_vote',
            'pollId': poll.id,
            'optionIndex': 0,
            'voterId': 'student-1',
          }),
        );
        final voteBroadcast1 = await nextMsg(iter1);
        final voteBroadcast2 = await nextMsg(iter2);
        expect(
          ClassroomSnapshot.fromJson(voteBroadcast1['classroom']).poll?.counts,
          [1, 0, 0],
        );
        expect(
          ClassroomSnapshot.fromJson(voteBroadcast2['classroom']).poll?.counts,
          [1, 0, 0],
        );

        // Duplicate vote from same voterId is ignored (no increment).
        s1.add(
          jsonEncode({
            'protocolVersion': 1,
            'type': 'poll_vote',
            'pollId': poll.id,
            'optionIndex': 1,
            'voterId': 'student-1',
          }),
        );
        // Security invariant: forged slide-control / blackout / whiteboard / malformed messages are ignored.
        s1.add(jsonEncode({'type': 'next'}));
        s1.add(jsonEncode({'action': 'next'}));
        s1.add(jsonEncode({'command': 'selectSlide', 'slideIndex': 1}));
        s1.add(jsonEncode({'action': 'black'}));
        s1.add(jsonEncode({'action': 'whiteboard'}));
        s1.add('not-valid-json{{{');

        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(repo.classroom.poll?.counts, [1, 0, 0]);
        expect(repo.snapshot.slideIndex, 0);
        expect(repo.snapshot.isBlack, isFalse);
        expect(repo.snapshot.isWhiteboard, isFalse);
      },
    );

    testWidgets(
      'ProjectionPollOverlay renders live bars and percentages when results are shown',
      (tester) async {
        const poll = QuickPoll(
          id: 'poll-1',
          preset: PollPreset.yesNo,
          question: 'Ficou claro?',
          options: ['Sim', 'Não'],
          counts: [3, 1],
          isOpen: true,
          showResultsOnProjection: true,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(dark: true),
            home: const Scaffold(body: ProjectionPollOverlay(poll: poll)),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Ficou claro?'), findsOneWidget);
        expect(find.text('Votação aberta'), findsOneWidget);
        expect(find.text('4 votos'), findsOneWidget);
        expect(find.text('Sim'), findsOneWidget);
        expect(find.text('Não'), findsOneWidget);
        expect(find.text('3 · 75%'), findsOneWidget);
        expect(find.text('1 · 25%'), findsOneWidget);
      },
    );

    testWidgets(
      'ViewerPollOverlay lets student vote once and displays "Voto registrado" + bar chart when shared',
      (tester) async {
        int? chosen;
        const openPoll = QuickPoll(
          id: 'poll-2',
          preset: PollPreset.yesNo,
          question: 'Prontos para o exercício?',
          options: ['Sim', 'Não'],
          counts: [0, 0],
          isOpen: true,
          showResultsOnProjection: false,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(dark: true),
            home: Scaffold(
              body: ViewerPollOverlay(
                poll: openPoll,
                votedOptionIndex: null,
                onVote: (index) => chosen = index,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Prontos para o exercício?'), findsOneWidget);
        await tester.tap(find.text('Sim'));
        await tester.pump();
        expect(chosen, 0);

        // After voting, with results shared on projection.
        const sharedPoll = QuickPoll(
          id: 'poll-2',
          preset: PollPreset.yesNo,
          question: 'Prontos para o exercício?',
          options: ['Sim', 'Não'],
          counts: [3, 1],
          isOpen: true,
          showResultsOnProjection: true,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(dark: true),
            home: Scaffold(
              body: ViewerPollOverlay(
                poll: sharedPoll,
                votedOptionIndex: 0,
                onVote: (index) => chosen = index,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Voto registrado: Sim'), findsOneWidget);
        expect(find.text('75% (3)'), findsOneWidget);
        expect(find.text('25% (1)'), findsOneWidget);
        expect(find.text('4 votos'), findsOneWidget);
        // Voting buttons are gone after voting.
        expect(find.byType(FilledButton), findsNothing);
      },
    );
  });
}

class _FixedDeckImporter extends SlideImportService {
  _FixedDeckImporter(this.deck);
  final Presentation deck;

  @override
  Future<Presentation> demo(void Function(ImportProgress) progress) async =>
      deck;
}

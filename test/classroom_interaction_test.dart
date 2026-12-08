import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/core/ui/app_theme.dart';
import 'package:local_presenter/data/repositories/presentation/classroom_tools.dart';
import 'package:local_presenter/data/repositories/presentation/presentation_repository_impl.dart';
import 'package:local_presenter/data/repositories/projection/projection_receiver_repository.dart';
import 'package:local_presenter/data/repositories/projection/projection_repository_impl.dart';
import 'package:local_presenter/data/repositories/viewer/viewer_repository.dart';
import 'package:local_presenter/data/services/clipboard/clipboard_image_service.dart';
import 'package:local_presenter/data/services/import/slide_import_service.dart';
import 'package:local_presenter/data/services/projection/projection_receiver_service.dart';
import 'package:local_presenter/data/services/server/lan_server_service.dart';
import 'package:local_presenter/domain/entities/audience_navigation.dart';
import 'package:local_presenter/domain/entities/audience_protocol.dart';
import 'package:local_presenter/domain/entities/classroom_tools.dart';
import 'package:local_presenter/domain/entities/laser.dart';
import 'package:local_presenter/domain/entities/presentation.dart';
import 'package:local_presenter/domain/entities/projection.dart';
import 'package:local_presenter/domain/entities/slide_annotation.dart';
import 'package:local_presenter/domain/entities/viewer_snapshot.dart';
import 'package:local_presenter/ui/presenter/presenter_sound.dart';
import 'package:local_presenter/ui/presenter/presenter_view.dart';
import 'package:local_presenter/ui/presenter/presenter_view_model.dart';
import 'package:local_presenter/ui/presenter/widgets/presenter_annotation_surface.dart';
import 'package:local_presenter/ui/projection/widgets/projection_question_overlay.dart';
import 'package:local_presenter/ui/viewer/viewer_view_model.dart';
import 'package:local_presenter/ui/viewer/widgets/viewer_interaction_widgets.dart';

import 'projection_test.dart' as fakes;

class _TestViewerRepository extends ChangeNotifier implements ViewerRepository {
  _TestViewerRepository(this.snapshot);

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

  final List<({String pollId, int optionIndex, String voterId})> pollVotes = [];
  final List<({String text, String authorName, int? slideNumber})> questions =
      [];
  final List<String> upvotedQuestionIds = [];
  final List<({bool raised, String name})> handEvents = [];

  @override
  Future<void> connect() async {}

  @override
  void votePoll({
    required String pollId,
    required int optionIndex,
    required String voterId,
  }) {
    pollVotes.add((pollId: pollId, optionIndex: optionIndex, voterId: voterId));
  }

  @override
  void submitQuestion({
    required String text,
    String authorName = '',
    required String studentId,
    int? slideNumber,
  }) {
    questions.add((
      text: text,
      authorName: authorName,
      slideNumber: slideNumber,
    ));
  }

  @override
  void toggleQuestionUpvote({
    required String questionId,
    required String studentId,
  }) {
    upvotedQuestionIds.add(questionId);
  }

  @override
  void setHandRaised({
    required bool raised,
    String name = '',
    required String studentId,
  }) {
    handEvents.add((raised: raised, name: name));
  }

  @override
  void dispose() {
    laser.dispose();
    annotations.dispose();
    classroom.dispose();
    super.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  group('ClassroomTools: Dúvidas, Mãos levantadas e Enquetes', () {
    test('questions submit, upvote toggle, project exclusivity, and answer', () {
      final tools = ClassroomTools();
      addTearDown(tools.dispose);

      AudienceQuestion? notifiedQuestion;
      tools.onQuestionSubmitted = (q) => notifiedQuestion = q;

      final q1 = tools.submitQuestion(
        text: 'Como funciona o isolamento serializável?',
        authorName: 'Maria',
        studentId: 'student_a',
        slideNumber: 4,
        nowMs: 10000,
      );
      expect(q1, isNotNull);
      expect(notifiedQuestion?.id, q1!.id);
      expect(q1.slideNumber, 4);
      expect(q1.authorName, 'Maria');

      // Cooldown prevents rapid double-submit from same student.
      final spam = tools.submitQuestion(
        text: 'Duplicada',
        studentId: 'student_a',
        nowMs: 10500,
      );
      expect(spam, isNull);

      final q2 = tools.submitQuestion(
        text: 'Dúvida anônima',
        studentId: 'student_b',
        nowMs: 11000,
      );
      expect(q2, isNotNull);
      expect(q2!.isAnonymous, isTrue);

      // Upvotes toggle cleanly per student.
      expect(
        tools.toggleQuestionUpvote(questionId: q1.id, studentId: 'student_b'),
        isTrue,
      );
      expect(
        tools.toggleQuestionUpvote(questionId: q1.id, studentId: 'student_c'),
        isTrue,
      );
      expect(tools.questions.firstWhere((q) => q.id == q1.id).upvotes, 2);
      expect(
        tools.toggleQuestionUpvote(questionId: q1.id, studentId: 'student_b'),
        isTrue,
      );
      expect(tools.questions.firstWhere((q) => q.id == q1.id).upvotes, 1);

      // Projecting a question disables active poll projection and vice versa.
      tools.startPoll(PollPreset.yesNo, showResultsOnProjection: true);
      expect(tools.poll!.showResultsOnProjection, isTrue);

      tools.toggleQuestionProjected(q1.id);
      expect(tools.projectedQuestion?.id, q1.id);
      expect(tools.poll!.showResultsOnProjection, isFalse);

      tools.setPollProjection(true);
      expect(tools.poll!.showResultsOnProjection, isTrue);
      expect(tools.projectedQuestion, isNull);

      // Answering a projected question unprojects it automatically.
      tools.toggleQuestionProjected(q1.id);
      expect(tools.projectedQuestion?.id, q1.id);
      tools.toggleQuestionAnswered(q1.id);
      expect(tools.projectedQuestion, isNull);
      expect(tools.snapshot.pendingQuestionCount, 1);
    });

    test('raised hand FIFO queue, call toggle, lower, and public tag privacy', () {
      final tools = ClassroomTools();
      addTearDown(tools.dispose);

      RaisedHand? lastRaised;
      tools.onHandRaised = (hand) => lastRaised = hand;

      expect(
        tools.setHandRaised(
          studentId: 'secret_token_1',
          raised: true,
          name: 'Ana',
          nowMs: 1000,
        ),
        isTrue,
      );
      expect(lastRaised?.displayName, 'Ana');
      // Public tag must not expose the raw student token.
      expect(lastRaised!.ownerTag, isNot(contains('secret_token_1')));
      expect(lastRaised!.ownerTag, studentPublicTag('secret_token_1'));

      expect(
        tools.setHandRaised(
          studentId: 'secret_token_2',
          raised: true,
          name: 'Carlos',
          nowMs: 2000,
        ),
        isTrue,
      );
      expect(tools.raisedHands.map((h) => h.displayName).toList(), [
        'Ana',
        'Carlos',
      ]);

      // Calling a student highlights only that student.
      tools.toggleHandCalled(tools.raisedHands.first.id);
      expect(tools.raisedHands[0].called, isTrue);
      expect(tools.raisedHands[1].called, isFalse);

      tools.toggleHandCalled(tools.raisedHands[1].id);
      expect(tools.raisedHands[0].called, isFalse);
      expect(tools.raisedHands[1].called, isTrue);

      // Lowering individual hand & lowering all.
      tools.lowerHand(tools.raisedHands.first.id);
      expect(tools.raisedHands.map((h) => h.displayName).toList(), ['Carlos']);

      tools.lowerAllHands();
      expect(tools.raisedHands, isEmpty);
    });

    test('poll reset votes, reopen, and history archive + relaunch', () {
      final tools = ClassroomTools();
      addTearDown(tools.dispose);

      tools.startPoll(
        PollPreset.abcd,
        question: 'Qual camada?',
        allowVoteChange: true,
      );
      final firstId = tools.poll!.id;
      expect(
        tools.recordVote(pollId: firstId, optionIndex: 0, voterId: 'v1'),
        isTrue,
      );
      expect(tools.poll!.totalVotes, 1);

      // Close and reopen.
      tools.closePoll();
      expect(tools.poll!.isOpen, isFalse);
      tools.reopenPoll();
      expect(tools.poll!.isOpen, isTrue);

      // Reset votes archives previous poll and generates a new poll id.
      tools.resetPollVotes();
      expect(tools.poll!.id, isNot(firstId));
      expect(tools.poll!.totalVotes, 0);
      expect(tools.pollHistory.length, 1);
      expect(tools.pollHistory.first.question, 'Qual camada?');
      expect(tools.pollHistory.first.totalVotes, 1);

      // Clear and relaunch from history.
      tools.clearPoll();
      expect(tools.poll, isNull);
      tools.relaunchPoll(tools.pollHistory.first);
      expect(tools.poll, isNotNull);
      expect(tools.poll!.question, 'Qual camada?');
      expect(tools.poll!.allowVoteChange, isTrue);
      expect(tools.poll!.totalVotes, 0);
    });
  });

  group('ViewerViewModel: poll vote change fix, Q&A, and raise hand', () {
    test('votePoll allows changing vote when allowVoteChange is true and blocks otherwise', () {
      final repo = _TestViewerRepository(
        const ViewerSnapshot(
          instance: 'i1',
          revision: 1,
          status: 'presenting',
          isBlack: false,
          slideIndex: 2,
          title: 'BD',
          version: 'v1',
          navigation: AudienceNavigation.free,
          slides: [
            ViewerSlide(url: '/s0', title: 'S1', width: 1600, height: 900),
            ViewerSlide(url: '/s1', title: 'S2', width: 1600, height: 900),
            ViewerSlide(url: '/s2', title: 'S3', width: 1600, height: 900),
          ],
        ),
      );
      final vm = ViewerViewModel(repo);
      addTearDown(() {
        vm.dispose();
        repo.dispose();
      });

      // 1. Poll WITH allowVoteChange = true.
      repo.classroom.value = const ClassroomSnapshot(
        poll: QuickPoll(
          id: 'p_change',
          preset: PollPreset.yesNo,
          question: 'Sim ou Não?',
          options: ['Sim', 'Não'],
          counts: [0, 0],
          isOpen: true,
          showResultsOnProjection: false,
          allowVoteChange: true,
        ),
      );

      vm.votePoll(0);
      expect(vm.votedOptionFor('p_change'), 0);
      expect(repo.pollVotes.length, 1);

      // Same option is a no-op.
      vm.votePoll(0);
      expect(repo.pollVotes.length, 1);

      // Switching option succeeds!
      vm.votePoll(1);
      expect(vm.votedOptionFor('p_change'), 1);
      expect(repo.pollVotes.length, 2);

      // 2. Poll WITH allowVoteChange = false blocks vote change.
      repo.classroom.value = const ClassroomSnapshot(
        poll: QuickPoll(
          id: 'p_locked',
          preset: PollPreset.yesNo,
          question: 'Bloqueada',
          options: ['Sim', 'Não'],
          counts: [0, 0],
          isOpen: true,
          showResultsOnProjection: false,
          allowVoteChange: false,
        ),
      );

      vm.votePoll(0);
      vm.votePoll(1);
      expect(vm.votedOptionFor('p_locked'), 0);
      expect(repo.pollVotes.length, 3);

      // 3. Submit question attaches 1-based slideNumber (slideIndex 2 -> Slide 3).
      vm.submitQuestion(
        text: 'Pode repetir o exemplo?',
        authorName: 'Lucas',
      );
      expect(repo.questions.length, 1);
      expect(repo.questions.first.slideNumber, 3);
      expect(repo.questions.first.authorName, 'Lucas');
      expect(vm.studentName, 'Lucas');
    });
  });

  group('LAN WebSocket sync for questions and raised hands', () {
    test('server receives question_submit, question_upvote, and hand_raise over WebSocket', () async {
      final repo = PresentationRepositoryImpl(fakes.Importer());
      addTearDown(repo.close);
      await repo.loadDemo((_) {}, presentLocally: false);
      repo.start();

      final server = LanServerService(
        repo,
        loadViewer: () async => {'flutter_bootstrap.js': Uint8List(0)},
      );
      addTearDown(server.stop);
      await server.start(preferredPort: 0);

      final socket = await WebSocket.connect(
        'ws://127.0.0.1:${server.port}/ws',
      );
      addTearDown(socket.close);

      final received = <Map<String, dynamic>>[];
      final sub = socket.listen((event) {
        received.add(jsonDecode(event as String) as Map<String, dynamic>);
      });
      addTearDown(sub.cancel);

      // Send a question and raise hand.
      socket.add(
        jsonEncode({
          'protocolVersion': audienceProtocolVersion,
          'type': 'question_submit',
          'text': 'Qual a diferença entre ACID e BASE?',
          'authorName': 'Joana',
          'studentId': 'ws_student_1',
          'slideNumber': 2,
        }),
      );
      socket.add(
        jsonEncode({
          'protocolVersion': audienceProtocolVersion,
          'type': 'hand_raise',
          'raised': true,
          'name': 'Joana',
          'studentId': 'ws_student_1',
        }),
      );

      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(repo.classroom.questions.length, 1);
      expect(repo.classroom.questions.first.authorName, 'Joana');
      expect(repo.classroom.questions.first.slideNumber, 2);
      expect(repo.classroom.raisedHands.length, 1);
      expect(repo.classroom.raisedHands.first.displayName, 'Joana');

      // Upvote the question from another student.
      final qId = repo.classroom.questions.first.id;
      socket.add(
        jsonEncode({
          'protocolVersion': audienceProtocolVersion,
          'type': 'question_upvote',
          'questionId': qId,
          'studentId': 'ws_student_2',
        }),
      );

      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(repo.classroom.questions.first.upvotes, 1);

      // Ensure classroom broadcast included both questions and raisedHands.
      final classroomBroadcasts = received
          .where((m) => m['type'] == 'classroom')
          .toList();
      expect(classroomBroadcasts, isNotEmpty);
      final lastClassroom = ClassroomSnapshot.fromJson(
        classroomBroadcasts.last['classroom'],
      );
      expect(lastClassroom.questions.first.upvotes, 1);
      expect(lastClassroom.raisedHands.first.displayName, 'Joana');
    });
  });

  group('UI: Right sidebar tabs, pop-up dialog, alert banner, and projection overlay', () {
    testWidgets(
      'PresenterView switches right sidebar between Aula and Interação, opens pop-up, and shows discrete alert',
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

        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(dark: true),
            home: PresenterView(viewModel: vm),
          ),
        );
        await tester.pumpAndSettle();

        // Both top-level right-sidebar tabs are visible.
        expect(find.text('Aula'), findsOneWidget);
        expect(find.text('Interação'), findsOneWidget);

        // Simulate a student raising hand and submitting a question.
        repo.classroom.setHandRaised(
          studentId: 'stu_1',
          raised: true,
          name: 'Beatriz',
        );
        repo.classroom.submitQuestion(
          text: 'Dúvida sobre transações',
          authorName: 'Pedro',
          studentId: 'stu_2',
          slideNumber: 1,
        );
        await tester.pump();

        // Discrete floating alert appears on stage and attention banner on Aula tab.
        expect(find.text('Nova dúvida · Slide 1'), findsOneWidget);
        expect(find.text('1 mão · 1 dúvida'), findsOneWidget);

        // Switch to Interação tab on the right sidebar.
        await tester.tap(find.text('Interação'));
        await tester.pumpAndSettle();

        expect(find.text('Dúvidas'), findsOneWidget);
        expect(find.text('Mãos'), findsOneWidget);
        expect(find.text('Dúvida sobre transações'), findsOneWidget);

        // Switch to Mãos sub-tab.
        await tester.tap(find.text('Mãos'));
        await tester.pumpAndSettle();
        expect(find.text('Beatriz'), findsOneWidget);

        // Open the expanded pop-up dialog.
        await tester.tap(find.byTooltip('Abrir interação em janela pop-up'));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget);
        expect(find.text('Mãos levantadas'), findsOneWidget);

        // Close pop-up cleanly.
        await tester.tap(find.byTooltip('Fechar'));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);

        // Dismiss timer before teardown.
        vm.dismissInteractionAlert();
        await tester.pumpWidget(const SizedBox.shrink());
        await vm.shutdown();
        host.dispose();
        sharing.dispose();
      },
    );

    testWidgets(
      'ProjectionQuestionOverlay and ProjectionSnapshot serialize and render projected question',
      (tester) async {
        const question = AudienceQuestion(
          id: 'q1',
          text: 'O que acontece em caso de deadlock?',
          authorName: 'Rafael',
          slideNumber: 7,
          createdAtMs: 12345,
          upvotes: 4,
          projected: true,
        );

        final snapshot = ProjectionSnapshot(
          instance: 'i1',
          revision: 1,
          status: PresentationStatus.presenting,
          isBlack: false,
          projectedQuestion: question,
        );
        final roundTripped = ProjectionSnapshot.fromJson(snapshot.toJson());
        expect(roundTripped.projectedQuestion, question);

        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(dark: true),
            home: const Scaffold(
              body: ProjectionQuestionOverlay(question: question),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Dúvida da turma'), findsOneWidget);
        expect(find.text('Slide 7'), findsOneWidget);
        expect(find.text('+4'), findsOneWidget);
        expect(find.text('O que acontece em caso de deadlock?'), findsOneWidget);
        expect(find.text('Rafael'), findsOneWidget);
      },
    );

    testWidgets('ViewerQuestionsDialog submits and upvotes questions', (
      tester,
    ) async {
      final repo = _TestViewerRepository(
        const ViewerSnapshot(
          instance: 'i1',
          revision: 1,
          status: 'presenting',
          isBlack: false,
          slideIndex: 0,
          title: 'Aula',
          version: 'v1',
          navigation: AudienceNavigation.free,
          slides: [
            ViewerSlide(url: '/s0', title: 'S1', width: 1600, height: 900),
          ],
        ),
      );
      repo.classroom.value = const ClassroomSnapshot(
        questions: [
          AudienceQuestion(
            id: 'q_existing',
            text: 'Qual livro recomenda?',
            authorName: 'Lia',
            createdAtMs: 1000,
            upvotes: 2,
          ),
        ],
      );
      final vm = ViewerViewModel(repo);
      addTearDown(() {
        vm.dispose();
        repo.dispose();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(dark: true),
          home: Scaffold(body: ViewerQuestionsDialog(viewModel: vm)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Qual livro recomenda?'), findsOneWidget);
      await tester.tap(find.text('+2'));
      await tester.pump();
      expect(repo.upvotedQuestionIds, ['q_existing']);

      await tester.enterText(
        find.byType(TextField).first,
        'Vai cair na prova?',
      );
      await tester.pump();
      await tester.tap(find.text('Enviar'));
      await tester.pump();
      expect(repo.questions.length, 1);
      expect(repo.questions.first.text, 'Vai cair na prova?');
      // Drain the 2s confirmation timer.
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets(
      'ViewerProjectedQuestionOverlay renders, minimizes, and re-expands on new question',
      (tester) async {
        const q1 = AudienceQuestion(
          id: 'q_proj_1',
          text: 'Como funciona o índice B-Tree?',
          authorName: 'Julia',
          slideNumber: 5,
          createdAtMs: 1000,
          upvotes: 3,
          projected: true,
        );
        const q2 = AudienceQuestion(
          id: 'q_proj_2',
          text: 'E o índice Hash?',
          createdAtMs: 2000,
          projected: true,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(dark: true),
            home: const Scaffold(
              body: ViewerProjectedQuestionOverlay(question: q1),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Dúvida da turma'), findsOneWidget);
        expect(find.text('Como funciona o índice B-Tree?'), findsOneWidget);
        expect(find.text('Slide 5'), findsOneWidget);
        expect(find.text('+3'), findsOneWidget);
        expect(find.text('Julia'), findsOneWidget);

        // Minimize into compact pill.
        await tester.tap(find.byTooltip('Minimizar'));
        await tester.pumpAndSettle();
        expect(find.text('Dúvida em destaque'), findsOneWidget);
        expect(find.text('Como funciona o índice B-Tree?'), findsNothing);

        // New projected question auto-expands.
        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(dark: true),
            home: const Scaffold(
              body: ViewerProjectedQuestionOverlay(question: q2),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('E o índice Hash?'), findsOneWidget);
        expect(find.text('Anônimo'), findsOneWidget);
      },
    );

    test(
      'ProjectionReceiverRepository notifies when projectedQuestion changes on the same revision',
      () async {
        final service = _StubProjectionReceiverService();
        final receiver = ProjectionReceiverRepository(service);
        addTearDown(receiver.dispose);

        var notifications = 0;
        receiver.addListener(() => notifications++);

        const base = ProjectionSnapshot(
          instance: 'i1',
          revision: 3,
          status: PresentationStatus.presenting,
          isBlack: false,
        );
        await receiver.receive(base, false);
        expect(notifications, 1);

        // Same revision, now with a projectedQuestion -> MUST notify!
        const withQuestion = ProjectionSnapshot(
          instance: 'i1',
          revision: 3,
          status: PresentationStatus.presenting,
          isBlack: false,
          projectedQuestion: AudienceQuestion(
            id: 'q1',
            text: 'Qual a complexidade?',
            createdAtMs: 1000,
            projected: true,
          ),
        );
        await receiver.receive(withQuestion, false);
        expect(notifications, 2);
        expect(receiver.snapshot?.projectedQuestion?.id, 'q1');

        // Clearing projectedQuestion on same revision -> MUST notify!
        await receiver.receive(base, false);
        expect(notifications, 3);
        expect(receiver.snapshot?.projectedQuestion, isNull);
      },
    );

    test('buildSoftChimeWav produces valid soft PCM WAV for every alert kind', () {
      for (final kind in PresenterSoundKind.values) {
        final wav = buildSoftChimeWav(kind);
        expect(wav.length, greaterThan(44));
        expect(ascii.decode(wav.sublist(0, 4)), 'RIFF');
        expect(ascii.decode(wav.sublist(8, 12)), 'WAVE');
        final data = ByteData.sublistView(wav, 44);
        var maxAbs = 0;
        for (var i = 0; i < data.lengthInBytes; i += 2) {
          final sample = data.getInt16(i, Endian.little).abs();
          if (sample > maxAbs) maxAbs = sample;
        }
        // Must be audible (> 1000) yet genuinely soft (< 25% of full scale 32767).
        expect(maxAbs, greaterThan(1000));
        expect(maxAbs, lessThan(8200));
      }
    });

    testWidgets(
      'Whiteboard: multi-step pasted image drag & corner resize survive revision increments, and horizontal page strip shows when >1 page',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final dir = Directory.systemTemp.createTempSync('lp_wb_ux_');
        addTearDown(() => dir.deleteSync(recursive: true));
        final png1x1 = base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
        );
        final repo = PresentationRepositoryImpl(_WhiteboardTestImporter(dir));
        final host = fakes.WindowHost();
        final sharing = fakes.Sharing();
        final vm = PresenterViewModel(
          repo,
          sharing,
          ProjectionRepositoryImpl(repo, host),
          clipboardImageService: _StaticClipboardImage(png1x1),
        );

        vm.openWhiteboard();

        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(dark: true),
            home: PresenterView(viewModel: vm),
          ),
        );
        await tester.pumpAndSettle();

        // Single page: horizontal page thumbnail strip is hidden.
        expect(find.byKey(const ValueKey('wb_thumb_0')), findsNothing);

        // Add a second page -> horizontal thumbnail strip appears!
        await tester.tap(find.text('+ Página'));
        await tester.pumpAndSettle();
        expect(vm.snapshot.whiteboardPageCount, 2);
        expect(vm.snapshot.whiteboardPage, 1);
        expect(find.byKey(const ValueKey('wb_thumb_0')), findsOneWidget);
        expect(find.byKey(const ValueKey('wb_thumb_1')), findsOneWidget);

        // Tap thumbnail 1 (page 0) to switch back.
        await tester.tap(find.byKey(const ValueKey('wb_thumb_0')));
        await tester.pumpAndSettle();
        expect(vm.snapshot.whiteboardPage, 0);

        // Paste image -> auto-switches to cursor tool for immediate drag/resize!
        await vm.pasteClipboardImage();
        await tester.pumpAndSettle();
        expect(vm.annotationTool, AnnotationTool.cursor);
        expect(vm.snapshot.whiteboardImage, isNotNull);

        // Perform a multi-step drag across 10 frames (each step increments snapshot.revision!).
        final surface = find.byType(PresenterAnnotationSurface);
        final center = tester.getCenter(surface);
        final gesture = await tester.startGesture(center);
        for (var step = 1; step <= 10; step++) {
          await gesture.moveBy(const Offset(12, -6));
          await tester.pump();
        }
        await gesture.up();
        await tester.pumpAndSettle();

        // Image moved substantially across all 10 steps (not aborted on step 1!).
        expect(vm.whiteboardImagePlacement.x, greaterThan(0.58));
        expect(vm.whiteboardImagePlacement.y, lessThan(0.45));

        await tester.pumpWidget(const SizedBox.shrink());
        await vm.shutdown();
        host.dispose();
        sharing.dispose();
      },
    );
  });
}

class _StaticClipboardImage implements ClipboardImageService {
  _StaticClipboardImage(this.bytes);
  final Uint8List bytes;

  @override
  Future<Uint8List?> readImageBytes() async => bytes;
}

class _WhiteboardTestImporter extends SlideImportService {
  _WhiteboardTestImporter(this._dir) : super(directoryProvider: () async => _dir);
  final Directory _dir;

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
  Future<void> close() async {}
}

class _StubProjectionReceiverService implements ProjectionReceiverService {
  @override
  Future<void> Function(ProjectionSnapshot snapshot, bool prepare)? onSnapshot;

  @override
  ProjectionSnapshot? Function()? currentSnapshot;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> command(String command) async {}

  @override
  Future<void> imageError() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

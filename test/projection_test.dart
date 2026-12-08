import 'package:local_presenter/data/services/server/audience_snapshot_message.dart';

import 'dart:async';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/data/repositories/presentation/presentation_repository_impl.dart';
import 'package:local_presenter/data/repositories/projection/projection_repository_impl.dart';
import 'package:local_presenter/data/repositories/projection/projection_receiver_repository.dart';
import 'package:local_presenter/data/repositories/sharing/sharing_repository.dart';
import 'package:local_presenter/data/services/import/slide_import_service.dart';
import 'package:local_presenter/data/services/projection/projection_window_service.dart';
import 'package:local_presenter/data/services/projection/projection_receiver_service.dart';
import 'package:local_presenter/domain/entities/presentation.dart';
import 'package:local_presenter/domain/entities/laser.dart';
import 'package:local_presenter/domain/entities/projection.dart';
import 'package:local_presenter/domain/entities/slide_annotation.dart';
import 'package:local_presenter/ui/presenter/presenter_view_model.dart';
import 'package:local_presenter/ui/projection/projection_view.dart';
import 'package:local_presenter/ui/projection/projection_view_model.dart';
import 'package:local_presenter/ui/widgets/whiteboard.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:result_dart/result_dart.dart';

class Importer extends SlideImportService {
  bool closed = false;
  @override
  Future<Presentation> demo(void Function(ImportProgress) progress) async =>
      const Presentation(
        version: 'deck',
        title: 'Aula',
        directory: 'slides',
        slides: [
          Slide(
            fileName: 'a.png',
            path: 'slides/a.png',
            width: 1600,
            height: 900,
            title: 'A',
          ),
          Slide(
            fileName: 'b.png',
            path: 'slides/b.png',
            width: 900,
            height: 1600,
            title: 'B',
          ),
          Slide(
            fileName: 'c.png',
            path: 'slides/c.png',
            width: 1600,
            height: 900,
            title: 'C',
          ),
        ],
      );
  @override
  Future<void> close() async {
    closed = true;
  }
}

class SteppedImporter extends Importer {
  @override
  Future<Presentation> demo(void Function(ImportProgress) progress) async =>
      Presentation(
        version: 'steps',
        title: 'Etapas',
        directory: 'slides',
        slides: [
          Slide.withFrames(
            title: 'Animado',
            frames: [
              const SlideFrame(
                fileName: 'a.png',
                path: 'slides/a.png',
                width: 1600,
                height: 900,
              ),
              const SlideFrame(
                fileName: 'a-1.png',
                path: 'slides/a-1.png',
                width: 1600,
                height: 900,
              ),
            ],
          ),
          const Slide(
            fileName: 'b.png',
            path: 'slides/b.png',
            width: 1600,
            height: 900,
            title: 'B',
          ),
        ],
      );
}

class WindowHost extends ProjectionWindowService {
  @override
  List<ProjectionMonitor> monitors = [
    const ProjectionMonitor(
      id: 'external',
      name: 'Projetor',
      bounds: Rect.fromLTWH(-1920, 0, 1920, 1080),
      scale: 1,
      isManager: false,
    ),
  ];
  @override
  String? selectedMonitorId = 'external';
  @override
  bool isOpen = false;
  @override
  String? warning;
  bool failOpen = false;
  Completer<void>? sendGate;
  final sent = <ProjectionSnapshot>[];
  void Function()? beforeShutdown;
  @override
  Future<void> initialize() async {}
  @override
  Future<void> refreshMonitors() async {}
  @override
  Future<void> selectMonitor(String id) async {
    selectedMonitorId = id;
    notifyListeners();
  }

  @override
  Future<void> open(ProjectionSnapshot snapshot) async {
    if (failOpen) throw StateError('Window creation failed');
    if (monitors.isEmpty) {
      warning = 'Conecte outro monitor';
      return;
    }
    isOpen = true;
    sent.add(snapshot);
    notifyListeners();
  }

  @override
  Future<void> send(ProjectionSnapshot snapshot) async {
    await sendGate?.future;
    sent.add(snapshot);
  }

  @override
  Future<void> close() async {
    isOpen = false;
    notifyListeners();
  }

  @override
  Future<void> shutdown() async {
    beforeShutdown?.call();
    await close();
  }
}

class Receiver extends ProjectionReceiverService {
  Receiver()
    : super(
        WindowController.fromWindowId('child'),
        WindowController.fromWindowId('manager'),
      );
  final commands = <String>[];
  int failures = 0;
  @override
  Future<void> initialize() async {}
  @override
  Future<void> command(String command) async {
    commands.add(command);
  }

  @override
  Future<void> imageError() async {
    failures++;
  }
}

class Sharing extends ChangeNotifier implements SharingRepository {
  @override
  bool isRunning = false;
  @override
  int connections = 0;
  bool failStart = false;
  void setConnections(int count) {
    connections = count;
    notifyListeners();
  }

  @override
  int get port => 8080;
  @override
  List<NetworkAddress> get addresses => [];
  @override
  String? get address => null;
  @override
  String? get url => isRunning ? 'http://192.168.1.10:8080/' : null;
  @override
  String? get warning => null;
  @override
  Future<void> refreshAddresses() async {}
  @override
  void selectAddress(String value) {}
  @override
  AsyncResult<Unit> start() async {
    if (failStart) return Failure(Exception('Rede indisponível'));
    isRunning = true;
    notifyListeners();
    return Success(unit);
  }

  @override
  AsyncResult<Unit> stop() async {
    isRunning = false;
    notifyListeners();
    return Success(unit);
  }

  @override
  Future<void> close() async {
    await stop();
  }
}

Future<void> flushMessages() => Future<void>.delayed(Duration.zero);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Importer importer;
  late PresentationRepositoryImpl presentation;
  late WindowHost host;
  late ProjectionRepositoryImpl projection;
  setUp(() async {
    importer = Importer();
    presentation = PresentationRepositoryImpl(importer);
    host = WindowHost();
    projection = ProjectionRepositoryImpl(presentation, host);
    await presentation.loadDemo((_) {});
  });
  tearDown(() async {
    await projection.shutdown();
    if (!importer.closed) await presentation.close();
    host.dispose();
  });

  test(
    'local payload includes file paths and neighbors, LAN payload keeps URLs',
    () {
      final local = ProjectionSnapshot.fromPresentation(presentation.snapshot);
      final decoded = ProjectionSnapshot.fromJson(local.toJson());
      expect(decoded.current!.path, 'slides/a.png');
      expect(decoded.neighbors.single.path, 'slides/b.png');
      expect(local.showsSlide, isFalse);
      expect(
        AudienceSnapshotMessage.encode(presentation.snapshot).toString(),
        isNot(contains('/slides/')),
      );
      presentation.start();
      final lan = AudienceSnapshotMessage.encode(presentation.snapshot)
          .toString();
      expect(lan, contains('/slides/deck/a.png'));
      expect(lan, isNot(contains('slides/a.png')));
    },
  );

  test('late opening, slide changes, black screen, end and reopening use authoritative state', () async {
    presentation.start();
    presentation.selectSlide(1);
    expect((await projection.open()).isSuccess(), isTrue);
    await flushMessages();
    expect(host.sent.last.current!.title, 'B');
    presentation.toggleBlack();
    await flushMessages();
    expect(host.sent.last.showsSlide, isFalse);
    presentation.toggleBlack();
    presentation.selectSlide(2);
    await flushMessages();
    expect(host.sent.last.current!.title, 'C');
    await projection.close();
    presentation.selectSlide(0);
    await projection.open();
    await flushMessages();
    expect(host.sent.last.current!.title, 'A');
    presentation.end();
    await flushMessages();
    expect(host.isOpen, isTrue);
    expect(host.sent.last.status, PresentationStatus.ended);
    expect(host.sent.last.showsSlide, isFalse);
  });

  test(
    'projection forwards the laser without changing the slide revision',
    () async {
      final receiver = ProjectionReceiverRepository(Receiver());
      addTearDown(receiver.dispose);
      presentation.start();
      await projection.open();
      await flushMessages();
      final original = host.sent.last;
      await receiver.receive(original, false);
      var slideNotifications = 0;
      receiver.addListener(() => slideNotifications++);

      const appearance = (
        shape: LaserShape.pin,
        color: LaserColor.yellow,
        size: LaserSize.large,
      );
      presentation.setLaser(
        (x: .4, y: .75),
        appearance: appearance,
        tracing: true,
      );
      await flushMessages();
      final withLaser = ProjectionSnapshot.fromJson(host.sent.last.toJson());
      expect(withLaser.revision, original.revision);
      await receiver.receive(withLaser, false);
      expect(
        receiver.laser.value,
        const LaserMark(x: .4, y: .75, appearance: appearance, stroke: 1),
      );
      expect(slideNotifications, 0);

      presentation.setLaser((x: .5, y: .8));
      presentation.next();
      await flushMessages();
      await receiver.receive(host.sent.last, false);
      await receiver.receive(withLaser, false);
      expect(receiver.laser.value, isNull);
      expect(slideNotifications, 1);
    },
  );

  test(
    'rapid changes converge to latest revision while a message is in flight',
    () async {
      presentation.start();
      await projection.open();
      await flushMessages();
      host.sendGate = Completer<void>();
      presentation.selectSlide(1);
      presentation.selectSlide(2);
      presentation.toggleBlack();
      host.sendGate!.complete();
      await flushMessages();
      expect(host.sent.last.revision, presentation.snapshot.revision);
      expect(host.sent.last.current!.title, 'C');
      expect(host.sent.last.isBlack, isTrue);
    },
  );

  test('projection shortcuts are routed to presentation and closing keeps lesson active', () async {
    presentation.start();
    await projection.open();
    host.onCommand!('next');
    expect(presentation.snapshot.slideIndex, 1);
    host.onCommand!('previous');
    expect(presentation.snapshot.slideIndex, 0);
    host.onCommand!('previous');
    expect(presentation.snapshot.slideIndex, 0);
    host.onCommand!('whiteboard');
    expect(presentation.snapshot.isWhiteboard, isTrue);
    host.onCommand!('next');
    expect(presentation.snapshot.slideIndex, 0);
    host.onCommand!('whiteboard');
    expect(presentation.snapshot.isWhiteboard, isFalse);
    host.onCommand!('black');
    expect(presentation.snapshot.isBlack, isTrue);
    host.onCommand!('close');
    await flushMessages();
    expect(host.isOpen, isFalse);
    expect(presentation.snapshot.status, PresentationStatus.presenting);
    presentation.end();
    host.onCommand!('next');
    expect(presentation.snapshot.slideIndex, 0);
  });

  test('window failure and single-monitor mode preserve web sharing and live management', () async {
    final sharing = Sharing();
    final vm = PresenterViewModel(presentation, sharing, projection);
    await vm.demo();
    vm.next();
    await vm.openProjection();
    await flushMessages();
    expect(host.sent.last.showsSlide, isTrue);
    expect(host.sent.last.slideIndex, 1);
    expect(sharing.isRunning, isFalse);
    sharing.failStart = true;
    await vm.openForAudience();
    expect(vm.error, contains('Rede indisponível'));
    expect(vm.panel, PresenterPanel.live);
    expect(vm.snapshot.status, PresentationStatus.local);
    expect(host.sent.last.showsSlide, isTrue);
    expect(vm.snapshot.slideIndex, 1);
    sharing.failStart = false;
    await vm.closeProjection();
    host.failOpen = true;
    await vm.openForAudience();
    expect(sharing.isRunning, isTrue);
    expect(vm.panel, PresenterPanel.sharing);
    expect(vm.snapshot.status, PresentationStatus.presenting);
    expect(vm.snapshot.slideIndex, 1);
    expect(vm.projectionWarning, isNull);
    expect(host.isOpen, isFalse);
    vm.closeSharingPanel();
    expect(vm.panel, PresenterPanel.live);
    expect(vm.snapshot.status, PresentationStatus.presenting);
    expect(vm.projectionWarning, isNull);
    expect(host.isOpen, isFalse);
    await vm.openProjection();
    expect(vm.projectionWarning, isNotNull);
    expect(host.isOpen, isFalse);
    expect(sharing.isRunning, isTrue);
    host.failOpen = false;
    host.monitors.clear();
    await vm.openProjection();
    expect(host.isOpen, isFalse);
    expect(sharing.isRunning, isTrue);
    vm.dispose();
    sharing.dispose();
  });

  test('receiver rejects stale revisions and different owners; repeated opening waits for frame', () async {
    final service = Receiver();
    final receiver = ProjectionReceiverRepository(service);
    await receiver.initialize();
    final old = ProjectionSnapshot.fromPresentation(presentation.snapshot);
    presentation.start();
    final current = ProjectionSnapshot.fromPresentation(presentation.snapshot);
    await receiver.receive(current, false);
    await receiver.receive(old, false);
    expect(receiver.snapshot!.revision, current.revision);
    await receiver.receive(
      ProjectionSnapshot(
        instance: 'other',
        revision: 999,
        status: PresentationStatus.ended,
        isBlack: false,
      ),
      false,
    );
    expect(receiver.snapshot!.instance, current.instance);
    final opening = receiver.receive(current, true);
    var prepared = false;
    unawaited(opening.then((_) => prepared = true));
    await flushMessages();
    expect(prepared, isFalse);
    receiver.frameReady(current.revision, failed: true);
    await opening;
    await flushMessages();
    receiver.frameReady(current.revision, failed: true);
    expect(service.failures, 1);
    await receiver.command('next');
    expect(service.commands, ['next']);
    receiver.dispose();
  });

  test(
    'projection shuts down before presentation files are released',
    () async {
      host.beforeShutdown = () => expect(importer.closed, isFalse);
      await projection.shutdown();
      await presentation.close();
      expect(importer.closed, isTrue);
    },
  );
  testWidgets('projection keyboard works without visible controls', (
    tester,
  ) async {
    final service = Receiver();
    final receiver = ProjectionReceiverRepository(service);
    await tester.pumpWidget(
      MaterialApp(
        home: ProjectionView(viewModel: ProjectionViewModel(receiver)),
      ),
    );
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyW);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.keyW);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyW);
    for (final key in [
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.pageDown,
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.pageUp,
      LogicalKeyboardKey.keyQ,
    ]) {
      await tester.sendKeyEvent(key);
    }
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(service.commands, [
      'black',
      'whiteboard',
      'next',
      'next',
      'next',
      'previous',
      'previous',
      'invitation',
      'close',
    ]);
    expect(find.byType(IconButton), findsNothing);

    const url = 'http://192.168.1.10:8080/';
    presentation.start();
    await receiver.receive(
      ProjectionSnapshot.fromPresentation(
        presentation.snapshot,
        showInvitation: true,
        invitationUrl: url,
      ),
      false,
    );
    await tester.pump();
    final slideBounds = tester.getRect(find.byType(Image));
    final qrBounds = tester.getRect(find.byType(QrImageView));
    expect(qrBounds.left, greaterThan(slideBounds.center.dx));
    expect(qrBounds.top, greaterThan(slideBounds.center.dy));
    expect(slideBounds.contains(qrBounds.bottomRight), isTrue);
    expect(
      tester.widget<QrImageView>(find.byType(QrImageView)).semanticsLabel,
      'QR Code para abrir $url',
    );

    presentation.toggleBlack();
    await receiver.receive(
      ProjectionSnapshot.fromPresentation(
        presentation.snapshot,
        showInvitation: true,
        invitationUrl: url,
      ),
      false,
    );
    await tester.pump();
    expect(find.byType(Image), findsNothing);
    expect(find.byType(QrImageView), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  test('projection follows steps inside a slide, including previous and neighbor prefetch', () async {
    final stepped = PresentationRepositoryImpl(SteppedImporter());
    final window = WindowHost();
    final repo = ProjectionRepositoryImpl(stepped, window);
    try {
      await stepped.loadDemo((_) {});
      stepped.start();
      await repo.open();
      await flushMessages();
      expect(window.sent.last.neighbors.single.path, 'slides/a-1.png');
      window.onCommand!('next');
      await flushMessages();
      expect(stepped.snapshot.slideIndex, 0);
      expect(stepped.snapshot.stepIndex, 1);
      expect(window.sent.last.current!.path, 'slides/a-1.png');
      window.onCommand!('next');
      await flushMessages();
      expect(stepped.snapshot.slideIndex, 1);
      window.onCommand!('previous');
      await flushMessages();
      expect(window.sent.last.current!.path, 'slides/a-1.png');
    } finally {
      await repo.shutdown();
      await stepped.close();
      window.dispose();
    }
  });

  test('smart sharing opens fullscreen QR on projection without leaving live panel and toggles modes', () async {
    final sharing = Sharing();
    final vm = PresenterViewModel(presentation, sharing, projection);
    addTearDown(() {
      vm.dispose();
      sharing.dispose();
    });
    await vm.demo();
    await vm.openProjection();
    await flushMessages();
    expect(vm.projectionOpen, isTrue);
    expect(vm.panel, PresenterPanel.live);

    await vm.openForAudience();
    await flushMessages();
    expect(vm.isSharing, isTrue);
    expect(vm.panel, PresenterPanel.live);
    expect(vm.projectionInvitationMode, ProjectionInvitationMode.fullscreen);
    expect(vm.projectionInvitationVisible, isTrue);
    expect(
      host.sent.last.invitationMode,
      ProjectionInvitationMode.fullscreen,
    );
    expect(host.sent.last.showInvitation, isTrue);
    expect(host.sent.last.showsInvitation, isTrue);

    vm.toggleFullscreenProjectionInvitation();
    await flushMessages();
    expect(vm.projectionInvitationMode, ProjectionInvitationMode.off);
    expect(vm.projectionInvitationVisible, isFalse);
    expect(host.sent.last.invitationMode, ProjectionInvitationMode.off);

    vm.toggleProjectionInvitation();
    await flushMessages();
    expect(vm.projectionInvitationMode, ProjectionInvitationMode.corner);
    expect(vm.projectionInvitationVisible, isTrue);
    expect(host.sent.last.invitationMode, ProjectionInvitationMode.corner);

    vm.setProjectionInvitationMode(ProjectionInvitationMode.fullscreen);
    await flushMessages();
    expect(
      host.sent.last.invitationMode,
      ProjectionInvitationMode.fullscreen,
    );

    vm.toggleProjectionInvitation();
    await flushMessages();
    expect(vm.projectionInvitationMode, ProjectionInvitationMode.off);
  });

  test('ProjectionSnapshot serializes invitationMode and whiteboard state with legacy fallback', () {
    presentation.start();
    presentation.toggleWhiteboard();
    presentation.addWhiteboardPage();
    presentation.setWhiteboardBackground(WhiteboardBackground.dark);
    final snapshot = ProjectionSnapshot.fromPresentation(
      presentation.snapshot,
      invitationMode: ProjectionInvitationMode.fullscreen,
      invitationUrl: 'http://192.168.1.10:8080/',
    );
    final json = snapshot.toJson();
    expect(json['invitationMode'], 'fullscreen');
    expect(json['showInvitation'], isTrue);
    expect(json['whiteboardPage'], 1);
    expect(json['whiteboardBackground'], 'dark');
    final decoded = ProjectionSnapshot.fromJson(json);
    expect(decoded.invitationMode, ProjectionInvitationMode.fullscreen);
    expect(decoded.showInvitation, isTrue);
    expect(decoded.whiteboardPage, 1);
    expect(decoded.whiteboardBackground, WhiteboardBackground.dark);

    final legacyJson = Map<String, Object?>.from(json)..remove('invitationMode');
    final legacyDecoded = ProjectionSnapshot.fromJson(legacyJson);
    expect(legacyDecoded.invitationMode, ProjectionInvitationMode.corner);
    expect(legacyDecoded.showInvitation, isTrue);
  });

  test('receiver notifies on invitationMode, whiteboardBackground and whiteboardPage changes at same revision', () async {
    final receiver = ProjectionReceiverRepository(Receiver());
    addTearDown(receiver.dispose);
    presentation.start();
    final base = ProjectionSnapshot.fromPresentation(
      presentation.snapshot,
      invitationMode: ProjectionInvitationMode.off,
      invitationUrl: 'http://192.168.1.10:8080/',
    );
    await receiver.receive(base, false);
    var notifications = 0;
    receiver.addListener(() => notifications++);

    await receiver.receive(
      ProjectionSnapshot.fromPresentation(
        presentation.snapshot,
        invitationMode: ProjectionInvitationMode.fullscreen,
        invitationUrl: 'http://192.168.1.10:8080/',
      ),
      false,
    );
    expect(notifications, 1);

    await receiver.receive(
      ProjectionSnapshot(
        instance: base.instance,
        revision: base.revision,
        status: base.status,
        isBlack: false,
        isWhiteboard: true,
        whiteboardPage: 1,
        whiteboardBackground: WhiteboardBackground.grid,
      ),
      false,
    );
    expect(notifications, 2);
  });

  testWidgets('projection renders fullscreen invitation overlay and whiteboard background', (
    tester,
  ) async {
    final service = Receiver();
    final receiver = ProjectionReceiverRepository(service);
    await tester.pumpWidget(
      MaterialApp(
        home: ProjectionView(viewModel: ProjectionViewModel(receiver)),
      ),
    );
    const url = 'http://192.168.1.10:8080/';
    presentation.start();
    presentation.toggleWhiteboard();
    presentation.setWhiteboardBackground(WhiteboardBackground.dark);
    await receiver.receive(
      ProjectionSnapshot.fromPresentation(
        presentation.snapshot,
        invitationMode: ProjectionInvitationMode.fullscreen,
        invitationUrl: url,
      ),
      false,
    );
    await tester.pump();
    expect(find.byType(Whiteboard), findsOneWidget);
    expect(
      tester.widget<Whiteboard>(find.byType(Whiteboard)).background,
      WhiteboardBackground.dark,
    );
    expect(find.text('Acompanhe a apresentação'), findsOneWidget);
    expect(
      find.text(
        'Na mesma rede local, aponte a câmera do celular para o QR Code.',
      ),
      findsOneWidget,
    );
    expect(find.text('192.168.1.10:8080'), findsOneWidget);
    expect(
      tester.widget<QrImageView>(find.byType(QrImageView)).semanticsLabel,
      'QR Code para abrir $url',
    );
    await tester.pumpWidget(const SizedBox());
  });
}

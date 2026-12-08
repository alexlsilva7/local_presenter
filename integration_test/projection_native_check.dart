// Standalone native check: each secondary engine must run this entry point
// directly. flutter_test's generated main does not forward engine arguments.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/widgets.dart';
import 'package:local_presenter/config/presenter_dependencies.dart';
import 'package:local_presenter/domain/entities/slide_annotation.dart';
import 'package:local_presenter/data/repositories/presentation/presentation_repository.dart';
import 'package:local_presenter/data/repositories/projection/projection_repository.dart';
import 'package:local_presenter/data/repositories/sharing/sharing_repository.dart';
import 'package:local_presenter/data/repositories/settings/invitation_monitor_preference.dart';
import 'package:local_presenter/data/repositories/settings/appearance_settings.dart';
import 'package:local_presenter/data/services/invitation/invitation_window_service.dart';
import 'package:local_presenter/domain/entities/projection.dart';
import 'package:local_presenter/domain/entities/appearance_theme.dart';
import 'package:local_presenter/main.dart' as app;
import 'package:local_presenter/ui/presenter/presenter_view_model.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

class SimulatedDisplays extends ScreenRetrieverPlatform {
  SimulatedDisplays(this.primary);
  final Display primary;
  bool connected = true;
  final events = StreamController<Map<String, dynamic>>.broadcast();
  @override
  Stream<Map<String, dynamic>> get onScreenEventReceiver => events.stream;
  @override
  Future<Display> getPrimaryDisplay() async => primary;
  @override
  Future<List<Display>> getAllDisplays() async => [
    primary,
    if (connected)
      Display(
        id: 'integration-projector',
        name: 'Projetor simulado',
        size: primary.size,
        visiblePosition:
            (primary.visiblePosition ?? Offset.zero) + const Offset(64, 0),
        visibleSize: primary.visibleSize,
        scaleFactor: primary.scaleFactor,
      ),
  ];
}

void check(bool value, String message) {
  if (!value) throw StateError(message);
}

Future<void> waitUntil(
  Future<bool> Function() condition, {
  String Function()? details,
}) async {
  final limit = DateTime.now().add(const Duration(seconds: 12));
  while (!await condition()) {
    if (DateTime.now().isAfter(limit)) {
      throw TimeoutException(
        details?.call() ?? 'Projection did not reach expected state',
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 80));
  }
}

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final window = await WindowController.fromCurrentEngine();
  stdout.writeln(
    'Native check engine ${window.windowId}: ${window.arguments.isEmpty ? 'management' : 'projection'}',
  );
  if (window.arguments.isNotEmpty) {
    await app.main(args);
    return;
  }
  final report = File(args.single);
  final stages = <String>[];
  final preferences = await Directory.systemTemp.createTemp(
    'presenter-qr-test-',
  );
  try {
    final primary = await screenRetriever.getPrimaryDisplay();
    final displays = SimulatedDisplays(primary);
    ScreenRetrieverPlatform.instance = displays;
    await app.runPresenter(
      appearanceSettings: AppearanceSettings(
        directoryProvider: () async => preferences,
      ),
      invitationMonitorPreference: InvitationMonitorPreference(
        directoryProvider: () async => preferences,
      ),
    );
    await WidgetsBinding.instance.endOfFrame;
    final vm = presenterInjector.get<PresenterViewModel>();
    final projection = presenterInjector.get<ProjectionRepository>();
    final presentation = presenterInjector.get<PresentationRepository>();
    final sharing = presenterInjector.get<SharingRepository>();
    await projection.initialize();
    await vm.demo();
    check(!vm.projectionOpen, 'Opening the file started projection');
    check(
      (await WindowController.getAll()).every((w) => w.arguments.isEmpty),
      'Opening the file created a projection window',
    );
    final unknownWindow = await WindowController.create(
      const WindowConfiguration(
        arguments: '{"type":"unknown-test-window"}',
        hiddenAtLaunch: true,
      ),
    );
    await waitUntil(
      () async => (await WindowController.getAll()).every(
        (candidate) => candidate.windowId != unknownWindow.windowId,
      ),
    );
    stages.add('unknown-window-does-not-start-presenter');
    await vm.openProjection();
    check(vm.projectionWarning == null, vm.projectionWarning ?? '');
    check(vm.projectionOpen, 'Projection did not open');
    WindowController child = (await WindowController.getAll()).singleWhere(
      (w) => w.arguments.isNotEmpty,
    );
    Future<Map> state() async => (await child.invokeMethod<Map>('status'))!;
    check(
      (await state())['appearance'] == AppearanceTheme.indigoCyan.name,
      'Projection did not start with the default theme',
    );
    await vm.setAppearance(AppearanceTheme.steelOrange);
    await waitUntil(
      () async =>
          (await state())['appearance'] == AppearanceTheme.steelOrange.name,
    );
    stages.add('projection-updates-theme-in-place');
    check(
      (await state())['fullscreen'] == true,
      'Projection is not fullscreen',
    );
    check((await state())['visible'] == true, 'Projection is not visible');
    check(
      (await state())['status'] == 'local' &&
          ((await state())['current'] as Map)['path'] ==
              vm.snapshot.currentFrame!.path &&
          !vm.isRunning,
      'Local slide did not reach the projection',
    );
    vm.next();
    await waitUntil(
      () async => (await state())['revision'] == vm.snapshot.revision,
    );
    stdout.writeln('Native check: opening classroom');
    await vm.openForAudience();
    await waitUntil(() async {
      final projected = await state();
      return projected['status'] == 'presenting' &&
          projected['invitationMode'] == 'fullscreen';
    });
    check(
      (await state())['invitationMode'] == 'fullscreen' &&
          vm.snapshot.slideIndex == 1,
      'Sharing did not show the fullscreen invitation on the current slide',
    );
    vm.toggleProjectionInvitation();
    await waitUntil(() async => (await state())['showInvitation'] == false);
    vm.closeSharingPanel();
    check(
      (await state())['revision'] == vm.snapshot.revision,
      'Initial state differs',
    );
    stages.add('native-window-fullscreen-initial-state');
    vm.next();
    await waitUntil(
      () async => (await state())['revision'] == vm.snapshot.revision,
    );
    check(
      ((await state())['current'] as Map)['path'] ==
          vm.snapshot.currentFrame!.path,
      'Slide did not sync',
    );
    final revision = vm.snapshot.revision;
    vm.toggleProjectionInvitation();
    await waitUntil(() async => (await state())['showInvitation'] == true);
    final withInvitation = await state();
    check(
      withInvitation['invitationUrl'] == vm.url &&
          (withInvitation['current'] as Map)['path'] ==
              vm.snapshot.currentFrame!.path,
      'Projected invitation changed the slide or used the wrong URL',
    );
    vm.toggleProjectionInvitation();
    await waitUntil(() async => (await state())['showInvitation'] == false);
    check(vm.snapshot.revision == revision, 'Invitation changed LAN state');
    stages.add('classroom-invitation-and-return');

    final popupService = presenterInjector.get<InvitationWindowService>();
    Future<WindowController> popup() async =>
        (await WindowController.getAll()).singleWhere(
          (window) => window.arguments.contains('"type":"invitation"'),
        );
    await vm.openInvitationWindow();
    var qrWindow = await popup();
    Future<Map> qrState() async =>
        (await qrWindow.invokeMethod<Map>('status'))!;
    final initialQr = await qrState();
    check(
      initialQr['visible'] == true &&
          initialQr['fullscreen'] == true &&
          initialQr['address'] == vm.url,
      'The QR window did not open with the sharing URL',
    );
    await vm.openInvitationWindow();
    check(
      (await popup()).windowId == qrWindow.windowId,
      'QR window was duplicated',
    );
    await popupService.moveToNextMonitor();
    final movedQr = await qrState();
    check(
      movedQr['fullscreen'] == true &&
          (await InvitationMonitorPreference(
                directoryProvider: () async => preferences,
              ).load())?.contains('integration-projector') ==
              true,
      'The QR window did not enter fullscreen or save the target monitor',
    );
    await popupService.update(null);
    await vm.openInvitationWindow();
    qrWindow = await popup();
    check(
      (await qrState())['fullscreen'] == true,
      'The QR window did not reopen on the saved monitor',
    );
    await popupService.update(null);
    check(
      (await state())['revision'] == revision &&
          (await state())['showInvitation'] == false,
      'The QR window changed the projected slide',
    );
    stages.add('independent-qr-window-monitor-preference');

    final frameName = presentation.snapshot.currentFrame!.fileName;
    presentation.annotations.add(
      frameName,
      const SlideAnnotation(AnnotationTool.arrow, [
        (x: .2, y: .3),
        (x: .8, y: .7),
      ], color: AnnotationColor.blue),
    );
    await waitUntil(() async {
      final marks = (await state())['annotations'] as List?;
      return marks?.length == 1 &&
          (marks!.first as Map)['tool'] == 'arrow' &&
          (marks.first as Map)['color'] == 'blue';
    });
    check(
      (await state())['revision'] == revision,
      'Annotation changed slide revision',
    );
    vm.toggleWhiteboard();
    await waitUntil(() async => (await state())['isWhiteboard'] == true);
    check((await state())['annotations'] == null, 'Board contains slide marks');
    final boardMark = SlideAnnotation(AnnotationTool.text, [
      (x: .2, y: .3),
    ], text: 'Exercício');
    vm.commitAnnotation(boardMark, vm.snapshot.revision);
    await waitUntil(
      () async =>
          ((await state())['annotations'] as List?)?.first['text'] ==
          'Exercício',
    );
    vm.toggleBlack();
    await waitUntil(() async => (await state())['isBlack'] == true);
    vm.toggleBlack();
    vm.toggleWhiteboard();
    await waitUntil(
      () async =>
          (await state())['isWhiteboard'] == false &&
          ((await state())['annotations'] as List?)?.first['tool'] == 'arrow',
    );
    stages.add('whiteboard-marks-blackout-and-return');
    presentation.annotations.undo(frameName);
    await waitUntil(() async => (await state())['annotations'] == null);
    stages.add('annotation-and-undo-reach-projector');
    presentation.setLaser((x: .30, y: .55), tracing: true);
    Map? receivedLaser;
    await waitUntil(
      () async {
        receivedLaser = (await state())['laser'] as Map?;
        final x = receivedLaser?['x'];
        return x is num &&
            (x - .30).abs() < .0001 &&
            receivedLaser?['stroke'] != null;
      },
      details: () {
        final local = presentation.laser.value;
        return 'Laser update did not reach projection. Local: ${local?.x}, stroke ${local?.stroke}. Projected: $receivedLaser. ${vm.projectionWarning ?? ''}';
      },
    );
    final stroke = ((await state())['laser'] as Map)['stroke'];
    presentation.setLaser((x: .70, y: .55), tracing: true);
    await waitUntil(() async {
      final mark = (await state())['laser'] as Map?;
      final x = mark?['x'];
      return x is num && (x - .70).abs() < .0001 && mark?['stroke'] == stroke;
    });
    stages.add('laser-stroke-follows-local-pointer');
    vm.toggleBlack();
    await waitUntil(() async => (await state())['isBlack'] == true);
    check((await state())['laser'] == null, 'Black screen retained laser');
    stages.add('slide-sync-black');
    await windowManager.minimize();
    check(
      (await state())['visible'] == true,
      'Minimizing management hid the projection',
    );
    await windowManager.restore();
    await windowManager.focus();
    stages.add('management-minimize');
    displays.connected = false;
    displays.events.add({'type': 'display-removed'});
    await waitUntil(() async => !vm.projectionOpen);
    check(
      (await state())['visible'] == false,
      'Disconnected projection stayed visible',
    );
    displays.connected = true;
    displays.events.add({'type': 'display-added'});
    await projection.refreshMonitors();
    check(!vm.projectionOpen, 'Projection automatically reopened on reconnect');
    await vm.openProjection();
    check(
      vm.projectionOpen && (await state())['isBlack'] == true,
      'Reopening did not restore state',
    );
    stages.add('simulated-disconnect-reconnect');
    final oldFrame = vm.snapshot.currentFrame!.path;
    final url = vm.url;
    await vm.importPaths([oldFrame]);
    await waitUntil(
      () async => (await state())['revision'] == vm.snapshot.revision,
    );
    final replaced = await state();
    check(
      replaced['status'] == 'presenting' &&
          replaced['slideIndex'] == 0 &&
          replaced['isBlack'] == false &&
          replaced['visible'] == true &&
          (replaced['current'] as Map)['path'] ==
              vm.snapshot.currentFrame!.path &&
          vm.snapshot.currentFrame!.path != oldFrame &&
          vm.url == url &&
          vm.isSharing,
      'The existing projection did not switch to the new file',
    );
    stages.add('live-file-replacement');
    vm.end();
    await waitUntil(() async => (await state())['status'] == 'ended');
    check((await state())['visible'] == true, 'Ending closed projection');
    await vm.closeProjection();
    check(
      (await WindowController.getAll()).length == 1,
      'Projection was not destroyed',
    );
    check(sharing.isRunning, 'Closing projection stopped web server');
    await vm.openProjection();
    child = (await WindowController.getAll()).singleWhere(
      (w) => w.arguments.isNotEmpty,
    );
    check(
      (await state())['status'] == 'ended',
      'New engine did not restore ended state',
    );
    stages.add('end-close-reopen');
    final bad = ProjectionSnapshot.fromPresentation(vm.snapshot).toJson();
    bad['revision'] = vm.snapshot.revision + 1;
    bad['status'] = 'presenting';
    bad['current'] = {
      'path': '${vm.presentation!.directory}/missing.png',
      'width': 10,
      'height': 10,
      'title': 'Missing',
    };
    await child.invokeMethod('snapshot', bad);
    await waitUntil(() async => vm.projectionWarning != null);
    stages.add('image-error-report');
    await projection.shutdown();
    check(
      (await WindowController.getAll()).length == 1,
      'Shutdown left a projection window',
    );
    vm.dispose();
    await sharing.close();
    await presentation.close();
    stages.add('shutdown-before-file-cleanup');
    await preferences.delete(recursive: true);
    await report.writeAsString(
      jsonEncode({
        'result': 'passed',
        'stages': stages,
        'simulatedDisplays': true,
        'physicalMixedDpiVerified': false,
      }),
    );
    exit(0);
  } catch (error, stack) {
    await preferences.delete(recursive: true);
    await report.writeAsString(
      jsonEncode({
        'result': 'failed',
        'stages': stages,
        'error': '$error',
        'stack': '$stack',
      }),
    );
    exit(1);
  }
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/data/repositories/settings/invitation_monitor_preference.dart';
import 'package:local_presenter/data/services/invitation/invitation_window_service.dart';
import 'package:local_presenter/domain/entities/appearance_theme.dart';
import 'package:local_presenter/ui/invitation/invitation_window_view.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:screen_retriever/screen_retriever.dart';

class _DisplayPlatform extends ScreenRetrieverPlatform {
  static const _primary = Display(id: 'primary', size: Size(1280, 720));

  @override
  Future<Display> getPrimaryDisplay() async => _primary;

  @override
  Future<List<Display>> getAllDisplays() async => [_primary];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('rejects a legacy receiver before sending QR window commands', () async {
    final directory = await Directory.systemTemp.createTemp('invitation-test-');
    addTearDown(directory.delete);
    final previousPlatform = ScreenRetrieverPlatform.instance;
    ScreenRetrieverPlatform.instance = _DisplayPlatform();
    addTearDown(() => ScreenRetrieverPlatform.instance = previousPlatform);
    final appearance = ValueNotifier(AppearanceTheme.standard);
    addTearDown(appearance.dispose);
    final service = InvitationWindowService(
      InvitationMonitorPreference(directoryProvider: () async => directory),
      appearance: appearance,
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const windowsChannel = MethodChannel('mixin.one/desktop_multi_window');
    const methodsChannel = MethodChannel(
      'mixin.one/desktop_multi_window/channels',
    );
    var creations = 0;
    var windowExists = false;
    var supportsInvitation = false;
    final commands = <String>[];
    final themes = <String>[];
    messenger.setMockMethodCallHandler(windowsChannel, (call) async {
      switch (call.method) {
        case 'createWindow':
          creations++;
          windowExists = true;
          return 'invitation-window-id';
        case 'getAllWindows':
          return [
            if (windowExists)
              {
                'windowId': 'invitation-window-id',
                'windowArgument': '{"type":"invitation"}',
              },
          ];
      }
      return null;
    });
    messenger.setMockMethodCallHandler(methodsChannel, (call) async {
      if (call.method != 'invokeMethod') return null;
      final message = call.arguments as Map;
      final method = message['method'] as String;
      commands.add(method);
      if (!supportsInvitation) {
        // The legacy projection handler immediately casts every payload to Map.
        final arguments = message['arguments'] as Map;
        expect(arguments, isEmpty);
        return null;
      }
      if (method == invitationWindowProtocol) return invitationWindowType;
      if (method == 'appearance') themes.add(message['arguments'] as String);
      if (method == 'close') windowExists = false;
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(windowsChannel, null);
      messenger.setMockMethodCallHandler(methodsChannel, null);
    });

    const address = 'http://192.168.1.10:8080/';
    for (var attempt = 0; attempt < 2; attempt++) {
      await expectLater(
        service.show(address),
        throwsA(
          predicate<Object>(
            (error) => error.toString().contains('versão antiga'),
          ),
        ),
      );
    }
    await service.update('http://192.168.1.11:8080/');
    await service.update(null);
    expect(commands, [invitationWindowProtocol, invitationWindowProtocol]);
    expect(creations, 1);

    supportsInvitation = true;
    await service.show(address);
    appearance.value = AppearanceTheme.violetPink;
    await service.update('http://192.168.1.12:8080/');
    await service.shutdown();
    expect(themes, ['indigoCyan', 'violetPink']);
    expect(commands.skip(2), [
      invitationWindowProtocol,
      'appearance',
      'address',
      'place',
      'appearance',
      'address',
      'close',
    ]);
    expect(windowExists, isFalse);
  });

  testWidgets('fills the window with a QR and routes Space and Escape', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const url = 'http://192.168.1.10:8080/';
    final address = ValueNotifier<String?>(url);
    addTearDown(address.dispose);
    var moves = 0;
    var closes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: InvitationWindowView(
          address: address,
          onNextMonitor: () async {
            moves++;
          },
          onClose: () => closes++,
        ),
      ),
    );
    expect(tester.getSize(find.byType(QrImageView)).height, greaterThan(400));
    expect(find.text('Apresentaqui'), findsOneWidget);
    expect(find.text('Acompanhe a apresentação'), findsOneWidget);
    expect(find.text('192.168.1.10:8080'), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    expect(moves, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(closes, 1);

    address.value = 'http://192.168.1.42:8081/';
    await tester.pump();
    expect(find.text('192.168.1.42:8081'), findsOneWidget);
  });
}

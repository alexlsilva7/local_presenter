import 'dart:async';
import 'dart:ui';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/foundation.dart';
import 'package:window_manager/window_manager.dart';

import '../../../domain/entities/appearance_theme.dart';
import 'invitation_window_service.dart';

class InvitationWindowReceiver {
  InvitationWindowReceiver(this._window);

  final WindowController _window;
  final _address = ValueNotifier<String?>(null);
  ValueListenable<String?> get address => _address;
  final _appearance = ValueNotifier(AppearanceTheme.standard);
  ValueListenable<AppearanceTheme> get appearance => _appearance;

  double get _scale => PlatformDispatcher.instance.views.first.devicePixelRatio;

  Future<void> initialize() async {
    await windowManager.ensureInitialized();
    await windowManager.setTitle('Apresentaqui · QR Code');
    await windowManager.setMinimumSize(const Size(300, 260));
    await _window.setWindowMethodHandler((call) async {
      switch (call.method) {
        case invitationWindowProtocol:
          return invitationWindowType;
        case 'address':
          _address.value = call.arguments as String;
        case 'appearance':
          _appearance.value = AppearanceTheme.fromId(call.arguments);
        case 'place':
          final bounds = (call.arguments as List).cast<double>();
          await windowManager.hide();
          await windowManager.setFullScreen(false);
          if (await windowManager.isMaximized()) {
            await windowManager.unmaximize();
          }
          if (await windowManager.isMinimized()) await windowManager.restore();
          await windowManager.setAsFrameless();
          final scale = _scale;
          await windowManager.setBounds(
            Rect.fromLTWH(
              bounds[0] / scale,
              bounds[1] / scale,
              bounds[2] / scale,
              bounds[3] / scale,
            ),
          );
          await windowManager.setFullScreen(true);
          await _focus();
        case 'focus':
          await _focus();
        case 'status':
          final bounds = await windowManager.getBounds();
          return {
            'visible': await windowManager.isVisible(),
            'fullscreen': await windowManager.isFullScreen(),
            'address': _address.value,
            'x': bounds.left * _scale,
            'y': bounds.top * _scale,
            'width': bounds.width * _scale,
            'height': bounds.height * _scale,
          };
        case 'close':
          await windowManager.hide();
          // Reply to the manager before closing this engine's native window.
          Timer(const Duration(milliseconds: 100), close);
      }
    });
  }

  Future<void> nextMonitor() => invitationWindowCommands
      .invokeMethod<void>('nextMonitor', _window.windowId)
      .timeout(const Duration(seconds: 8));

  Future<void> close() => windowManager.close();

  Future<void> _focus() async {
    if (await windowManager.isMinimized()) await windowManager.restore();
    await windowManager.show();
    await windowManager.focus();
  }
}

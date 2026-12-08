import 'dart:async';
import 'dart:ui';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:window_manager/window_manager.dart';

import '../../../domain/entities/projection.dart';

class ProjectionReceiverService with WindowListener {
  ProjectionReceiverService(this._self, this._manager);
  final WindowController _self, _manager;
  Future<void> Function(ProjectionSnapshot snapshot, bool prepare)? onSnapshot;
  ProjectionSnapshot? Function()? currentSnapshot;
  Future<void> initialize() async {
    await windowManager.ensureInitialized();
    await windowManager.setPreventClose(true);
    windowManager.addListener(this);
    await _self.setWindowMethodHandler((call) async {
      switch (call.method) {
        case 'status':
          return {
            ...?currentSnapshot?.call()?.toJson(),
            'visible': await windowManager.isVisible(),
            'fullscreen': await windowManager.isFullScreen(),
          };
        case 'snapshot':
          await onSnapshot?.call(
            ProjectionSnapshot.fromJson(call.arguments as Map),
            false,
          );
        case 'present':
          final args = call.arguments as Map;
          await onSnapshot?.call(
            ProjectionSnapshot.fromJson(args['snapshot'] as Map),
            true,
          );
          await _move(args['bounds'] as Map);
        case 'move':
          await _move(call.arguments as Map);
        case 'close':
          await windowManager.hide();
          // Return the channel reply before destroying its engine.
          Timer(const Duration(milliseconds: 100), () async {
            windowManager.removeListener(this);
            await windowManager.setPreventClose(false);
            // In this plugin, destroy() posts WM_QUIT for the entire process.
            // close() targets only this HWND after preventClose is disabled.
            await windowManager.close();
          });
      }
    });
    await _manager.invokeMethod('ready', {'windowId': _self.windowId});
  }

  Future<void> _move(Map args) async {
    await windowManager.hide();
    await windowManager.setFullScreen(false);
    await windowManager.setAsFrameless();
    // window_manager expects coordinates divided by this window's CURRENT DPI,
    // not the target monitor's DPI. Native fullscreen then uses the target HWND.
    final scale = PlatformDispatcher.instance.views.first.devicePixelRatio;
    await windowManager.setBounds(
      Rect.fromLTWH(
        (args['x'] as num).toDouble() / scale,
        (args['y'] as num).toDouble() / scale,
        (args['width'] as num).toDouble() / scale,
        (args['height'] as num).toDouble() / scale,
      ),
    );
    await windowManager.setFullScreen(true);
    await windowManager.show(inactive: true);
  }

  Future<void> command(String command) => _manager.invokeMethod('command', {
    'windowId': _self.windowId,
    'command': command,
  });
  Future<void> imageError() =>
      _manager.invokeMethod('imageError', {'windowId': _self.windowId});
  @override
  void onWindowClose() => unawaited(command('close'));
}

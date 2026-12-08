import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/foundation.dart';
import 'package:screen_retriever/screen_retriever.dart';

import '../../../core/exceptions/app_exception.dart';
import '../../../domain/entities/appearance_theme.dart';
import '../../repositories/settings/invitation_monitor_preference.dart';

const invitationWindowType = 'invitation';
const invitationWindowProtocol = 'invitationProtocol';
const invitationWindowCommands = WindowMethodChannel(
  'local_presenter/invitation',
  mode: ChannelMode.unidirectional,
);

class InvitationWindowService {
  InvitationWindowService(this._preference, {this.appearance}) {
    appearance?.addListener(_appearanceChanged);
  }

  final InvitationMonitorPreference _preference;
  final ValueListenable<AppearanceTheme>? appearance;
  WindowController? _window;
  Future<void> _pending = Future.value();
  bool _registered = false, _closed = false, _receiverReady = false;
  String? _address, _currentMonitor;

  Future<void> _sendAppearance(WindowController window) => window
      .invokeMethod<void>(
        'appearance',
        (appearance?.value ?? AppearanceTheme.standard).name,
      )
      .timeout(const Duration(seconds: 4));

  void _appearanceChanged() {
    unawaited(
      _serialize(() async {
        if (_closed || !_receiverReady) return;
        if (await _existingWindow() case final window?) {
          await _sendAppearance(window);
        }
      }).catchError((Object error) {
        debugPrint(
          'Não foi possível atualizar o tema da janela do QR Code: $error',
        );
      }),
    );
  }

  Future<void> _serialize(Future<void> Function() action) {
    final operation = _pending.then((_) => action());
    _pending = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }

  Future<void> _register() async {
    if (_registered) return;
    await invitationWindowCommands.setMethodCallHandler((call) async {
      if (_receiverReady &&
          call.method == 'nextMonitor' &&
          call.arguments == _window?.windowId) {
        await moveToNextMonitor();
      }
    });
    _registered = true;
  }

  Future<WindowController?> _existingWindow() async {
    final window = _window;
    if (window == null) return null;
    if ((await WindowController.getAll()).any(
      (w) => w.windowId == window.windowId,
    )) {
      return window;
    }
    _window = null;
    _receiverReady = false;
    return null;
  }

  Future<void> show(String address) {
    if (_closed) return Future.value();
    _address = address;
    return _serialize(() async {
      final existing = await _existingWindow();
      final address = _address;
      if (address == null || _closed) return;
      if (existing != null && _receiverReady) {
        await _sendAppearance(existing);
        await existing
            .invokeMethod('address', address)
            .timeout(const Duration(seconds: 4));
        await existing
            .invokeMethod('focus')
            .timeout(const Duration(seconds: 4));
        return;
      }
      final primary = await screenRetriever.getPrimaryDisplay();
      final displays = await screenRetriever.getAllDisplays();
      String? preferred;
      try {
        preferred = await _preference.load();
      } catch (error) {
        debugPrint('Não foi possível ler o monitor do QR Code: $error');
      }
      final target =
          displays.where((d) => _monitorKey(d) == preferred).firstOrNull ??
          primary;
      await _register();
      try {
        final window = _window =
            existing ??
            await WindowController.create(
              WindowConfiguration(
                arguments: jsonEncode({'type': invitationWindowType}),
                hiddenAtLaunch: true,
              ),
            );
        await _waitForReceiver(window);
        _receiverReady = true;
        final currentAddress = _address;
        if (currentAddress == null || _closed) {
          await _close();
          return;
        }
        await _sendAppearance(window);
        await window
            .invokeMethod('address', currentAddress)
            .timeout(const Duration(seconds: 4));
        await _place(window, target);
      } catch (_) {
        try {
          await _close();
        } catch (error) {
          debugPrint('Não foi possível fechar a janela do QR Code: $error');
        }
        rethrow;
      }
    });
  }

  Future<void> _waitForReceiver(WindowController window) async {
    final elapsed = Stopwatch()..start();
    while (elapsed.elapsed < const Duration(seconds: 10)) {
      try {
        // An older child may have registered the presenter's map-based handler.
        final protocol = await window
            .invokeMethod<Object>(
              invitationWindowProtocol,
              const <String, Object>{},
            )
            .timeout(const Duration(seconds: 2));
        if (protocol == invitationWindowType) return;
        throw const AppException(
          'A janela do QR Code carregou uma versão antiga. Feche e abra o Apresentaqui novamente.',
        );
      } on WindowChannelException catch (error) {
        if (error.code != 'CHANNEL_UNREGISTERED' &&
            error.code != 'CHANNEL_NOT_FOUND') {
          rethrow;
        }
        if (await _existingWindow() == null) break;
        await Future<void>.delayed(const Duration(milliseconds: 80));
      } on TimeoutException {
        // The receiver may still be starting while the native channel exists.
      }
    }
    throw const AppException(
      'A janela do QR Code não terminou de iniciar. Feche e abra o Apresentaqui novamente.',
    );
  }

  Future<void> moveToNextMonitor() => _serialize(() async {
    if (_closed || _address == null || !_receiverReady) return;
    final window = await _existingWindow();
    if (window == null) return;
    final displays = await screenRetriever.getAllDisplays();
    if (displays.length < 2) return;
    final index = displays.indexWhere((d) => _monitorKey(d) == _currentMonitor);
    final target = displays[(index + 1) % displays.length];
    await _place(window, target);
    await _preference.save(_monitorKey(target));
  });

  Future<void> _place(WindowController window, Display display) async {
    final scale = display.scaleFactor?.toDouble() ?? 1.0;
    final origin = (display.visiblePosition ?? Offset.zero) * scale;
    final area = (display.visibleSize ?? display.size) * scale;
    final bounds = origin & area;
    await window
        .invokeMethod('place', [
          bounds.left,
          bounds.top,
          bounds.width,
          bounds.height,
        ])
        .timeout(const Duration(seconds: 4));
    _currentMonitor = _monitorKey(display);
  }

  // Windows can return an empty or shared device ID for identical monitors.
  String _monitorKey(Display display) => '${display.id}|${display.name ?? ''}';

  Future<void> update(String? address) {
    if (_closed || _address == null || _address == address) {
      return Future.value();
    }
    _address = address;
    return _serialize(() async {
      if (address == null) {
        await _close();
      } else if (_receiverReady && _address != null) {
        final latest = _address!;
        if (await _existingWindow() case final window?) {
          await window
              .invokeMethod('address', latest)
              .timeout(const Duration(seconds: 4));
        }
      }
    });
  }

  Future<void> _close() async {
    final window = await _existingWindow();
    if (window == null) return;
    await window.hide();
    // The old engine has no QR close handler. Keep it hidden and tracked so a
    // retry can probe it again without spawning another incompatible window.
    if (!_receiverReady) return;
    try {
      await window.invokeMethod('close').timeout(const Duration(seconds: 4));
    } on WindowChannelException {
      if (await _existingWindow() == null) return;
      rethrow;
    }
    for (var attempt = 0; attempt < 40; attempt++) {
      if (await _existingWindow() == null) return;
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
    throw const AppException(
      'A janela do QR Code não respondeu ao fechamento.',
    );
  }

  Future<void> shutdown() async {
    _closed = true;
    appearance?.removeListener(_appearanceChanged);
    try {
      await _serialize(_close);
    } finally {
      if (_registered) {
        await invitationWindowCommands.setMethodCallHandler(null);
      }
    }
  }
}

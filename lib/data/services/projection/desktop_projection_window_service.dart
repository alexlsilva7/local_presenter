import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

import '../../../core/exceptions/app_exception.dart';
import '../../../domain/entities/projection.dart';
import 'projection_window_service.dart';

class DesktopProjectionWindowService extends ProjectionWindowService
    with ScreenListener, WindowListener {
  WindowController? _manager, _child;
  Completer<void>? _ready;
  StreamSubscription<void>? _windowsSubscription;
  Future<void>? _initialization, _opening;
  Timer? _displayPoll;
  bool _initialized = false;
  List<ProjectionMonitor> _monitors = [];
  String? _selected, _warning;
  bool _visible = false,
      _closing = false,
      _refreshing = false,
      _refreshAgain = false;
  @override
  List<ProjectionMonitor> get monitors => List.unmodifiable(_monitors);
  @override
  String? get selectedMonitorId => _selected;
  @override
  bool get isOpen => _visible;
  @override
  String? get warning => _warning;
  @override
  Future<void> initialize() async {
    if (_initialized) return;
    if (_initialization != null) return _initialization;
    final task = _initialize();
    _initialization = task;
    try {
      await task;
      _initialized = true;
    } finally {
      _initialization = null;
    }
  }

  Future<void> _initialize() async {
    await windowManager.ensureInitialized();
    _manager = await WindowController.fromCurrentEngine();
    await _manager!.setWindowMethodHandler((call) async {
      final data = call.arguments;
      if (data is! Map || data['windowId'] is! String) return;
      // Only the one projection owned by this service can send commands.
      if (_child != null && data['windowId'] != _child!.windowId) return;
      if (call.method == 'ready') {
        if (_ready != null && !_ready!.isCompleted) _ready!.complete();
      } else if (_child == null || _closing) {
        return;
      } else if (call.method == 'command') {
        onCommand?.call(data['command'] as String);
      } else if (call.method == 'imageError') {
        onError?.call(
          'Não foi possível carregar o slide na projeção. Verifique o arquivo e tente novamente.',
        );
      }
    });
    await refreshMonitors();
    screenRetriever.addListener(this);
    windowManager.addListener(this);
    _windowsSubscription = onWindowsChanged.listen(
      (_) => unawaited(_checkChild()),
    );
    // screen_retriever 0.2 reports count changes, but not every DPI/layout change.
    _displayPoll = Timer.periodic(
      const Duration(seconds: 2),
      (_) => unawaited(_refreshSafely()),
    );
  }

  Future<void> _checkChild() async {
    if (_closing || _child == null) return;
    try {
      final id = _child!.windowId;
      final windows = await WindowController.getAll();
      if (_closing) return;
      if (_child?.windowId == id && !windows.any((w) => w.windowId == id)) {
        _child = null;
        _visible = false;
        notifyListeners();
      }
    } catch (_) {
      /* A subsequent open retries detection. */
    }
  }

  @override
  void onScreenEvent(String eventName) => unawaited(_refreshSafely());
  @override
  void onWindowMoved() => unawaited(_refreshSafely());
  Future<void> _refreshSafely() async {
    try {
      await refreshMonitors();
    } catch (_) {
      _warning = 'Não foi possível atualizar os monitores.';
      if (!_closing) notifyListeners();
    }
  }

  @override
  Future<void> refreshMonitors() async {
    if (_closing) return;
    if (_refreshing) {
      _refreshAgain = true;
      return;
    }
    _refreshing = true;
    try {
      do {
        _refreshAgain = false;
        final displays = await screenRetriever.getAllDisplays();
        final managerBounds = await windowManager.getBounds();
        final managerCenter =
            managerBounds.center *
            PlatformDispatcher.instance.views.first.devicePixelRatio;
        final primary = await screenRetriever.getPrimaryDisplay();
        if (_closing) return;
        final managerDisplay = displays
            .where(
              (d) => Rect.fromLTWH(
                (d.visiblePosition?.dx ?? 0) * (d.scaleFactor ?? 1),
                (d.visiblePosition?.dy ?? 0) * (d.scaleFactor ?? 1),
                d.size.width * (d.scaleFactor ?? 1),
                d.size.height * (d.scaleFactor ?? 1),
              ).contains(managerCenter),
            )
            .firstOrNull;
        final managerId = managerDisplay?.id ?? primary.id;
        final previous = _monitors.where((d) => d.id == _selected).firstOrNull;
        _monitors = [
          for (final d in displays)
            ProjectionMonitor(
              id: d.id,
              name: d.name ?? 'Monitor ${displays.indexOf(d) + 1}',
              bounds: Rect.fromLTWH(
                (d.visiblePosition?.dx ?? 0) * (d.scaleFactor ?? 1),
                (d.visiblePosition?.dy ?? 0) * (d.scaleFactor ?? 1),
                (d.visibleSize ?? d.size).width * (d.scaleFactor ?? 1),
                (d.visibleSize ?? d.size).height * (d.scaleFactor ?? 1),
              ),
              scale: d.scaleFactor?.toDouble() ?? 1,
              isManager: d.id == managerId,
              resolution: d.size * (d.scaleFactor?.toDouble() ?? 1),
            ),
        ];
        final target = _monitors
            .where((d) => d.id == _selected && !d.isManager)
            .firstOrNull;
        if (target == null) {
          if (_visible && _child != null) {
            await _child!.hide();
            _visible = false;
            _warning = 'O monitor da projeção ficou indisponível. Reconecte e clique em Ativar projeção.';
          }
          _selected = _monitors.where((d) => !d.isManager).firstOrNull?.id;
        } else if (_visible &&
            previous != null &&
            (previous.bounds != target.bounds ||
                previous.scale != target.scale)) {
          await _move(target);
        }
        if (!_closing) notifyListeners();
      } while (_refreshAgain && !_closing);
    } finally {
      _refreshing = false;
    }
  }

  Map<String, Object> _bounds(ProjectionMonitor target) => {
    'x': target.bounds.left,
    'y': target.bounds.top,
    'width': target.bounds.width,
    'height': target.bounds.height,
  };
  Future<void> _move(ProjectionMonitor target) async {
    await _child!
        .invokeMethod('move', _bounds(target))
        .timeout(const Duration(seconds: 8));
    await windowManager.focus();
  }

  @override
  Future<void> selectMonitor(String id) async {
    final target = _monitors
        .where((d) => d.id == id && !d.isManager)
        .firstOrNull;
    if (target == null) {
      throw const AppException(
        'Escolha um monitor diferente do gerenciamento.',
      );
    }
    if (_visible) await _move(target);
    _selected = id;
    _warning = null;
    notifyListeners();
  }

  @override
  Future<void> open(ProjectionSnapshot snapshot) => _opening = _open(snapshot);
  Future<void> _open(ProjectionSnapshot snapshot) async {
    if (_closing) {
      throw const AppException('O aplicativo está sendo encerrado.');
    }
    await initialize();
    await refreshMonitors();
    final target = _monitors
        .where((d) => d.id == _selected && !d.isManager)
        .firstOrNull;
    if (target == null) {
      _warning =
          'Conecte outro monitor e use o modo Estender do Windows (Win + P).';
      notifyListeners();
      return;
    }
    try {
      if (_child == null) {
        _ready = Completer<void>();
        _child = await WindowController.create(
          WindowConfiguration(
            hiddenAtLaunch: true,
            arguments: jsonEncode({
              'type': 'projection',
              'managerId': _manager!.windowId,
            }),
          ),
        );
        await _ready!.future.timeout(const Duration(seconds: 15));
      }
      if (_closing) {
        throw const AppException('O aplicativo está sendo encerrado.');
      }
      await _child!
          .invokeMethod('present', {
            'bounds': _bounds(target),
            'snapshot': snapshot.toJson(),
          })
          .timeout(const Duration(seconds: 15));
      _visible = true;
      _warning = null;
      await windowManager.focus();
      notifyListeners();
    } catch (_) {
      await close();
      rethrow;
    }
  }

  @override
  Future<void> send(ProjectionSnapshot snapshot) async {
    if (!_visible || _child == null) return;
    await _child!
        .invokeMethod('snapshot', snapshot.toJson())
        .timeout(const Duration(seconds: 8));
  }

  @override
  Future<void> close() async {
    final child = _child;
    if (child == null) return;
    await child.hide();
    _visible = false;
    await child.invokeMethod('close').timeout(const Duration(seconds: 3));
    for (var i = 0; i < 100; i++) {
      if (!(await WindowController.getAll()).any(
        (w) => w.windowId == child.windowId,
      )) {
        _child = null;
        if (!_closing) {
          await windowManager.focus();
          notifyListeners();
        }
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
    throw const AppException(
      'A janela de projeção não respondeu ao fechamento.',
    );
  }

  @override
  Future<void> shutdown() async {
    _closing = true;
    try {
      await _opening;
    } catch (_) {
      /* Close below retries cleanup. */
    }
    try {
      await _initialization;
    } catch (_) {
      /* Initialization may have failed. */
    }
    _displayPoll?.cancel();
    screenRetriever.removeListener(this);
    windowManager.removeListener(this);
    await _windowsSubscription?.cancel();
    await close();
    await _manager?.setWindowMethodHandler(null);
    dispose();
  }
}

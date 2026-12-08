import 'package:flutter/foundation.dart';

class LessonClock extends ChangeNotifier {
  LessonClock({Stopwatch? stopwatch, this._goal})
    : _watch = stopwatch ?? Stopwatch() {
    final elapsedMs = elapsed.inMilliseconds;
    if (running) {
      _startedAtMs = DateTime.now().millisecondsSinceEpoch - elapsedMs;
    } else {
      _accumulatedMs = elapsedMs;
    }
  }

  final Stopwatch _watch;
  Duration? _goal;
  int _revision = 0;
  int? _startedAtMs;
  int _accumulatedMs = 0;

  Duration get elapsed => _watch.elapsed;
  bool get running => _watch.isRunning;
  Duration? get goal => _goal;

  void setRunning(bool value) {
    if (running == value) return;
    if (value) {
      _startedAtMs = DateTime.now().millisecondsSinceEpoch;
      _watch.start();
    } else {
      _watch.stop();
      _accumulatedMs = elapsed.inMilliseconds;
      _startedAtMs = null;
    }
    _changed();
  }

  void reset() {
    _watch.reset();
    _accumulatedMs = 0;
    _startedAtMs = running ? DateTime.now().millisecondsSinceEpoch : null;
    _changed();
  }

  void setGoal(Duration? value) {
    if (_goal == value) return;
    _goal = value;
    _changed();
  }

  void beginLesson() {
    _watch
      ..reset()
      ..start();
    _startedAtMs = DateTime.now().millisecondsSinceEpoch;
    _accumulatedMs = 0;
    _goal = null;
    _changed();
  }

  void _changed() {
    _revision++;
    notifyListeners();
  }

  Map<String, Object?> toJson() => {
    'startedAtMs': _startedAtMs,
    'accumulatedMs': _accumulatedMs,
    'elapsedMs': elapsed.inMilliseconds,
    'running': running,
    'goalMinutes': goal?.inMinutes,
    'revision': _revision,
  };
}

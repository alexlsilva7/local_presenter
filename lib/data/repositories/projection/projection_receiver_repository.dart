import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../domain/entities/laser.dart';
import '../../../domain/entities/slide_annotation.dart';
import '../../../domain/entities/projection.dart';
import '../../services/projection/projection_receiver_service.dart';

/// State local to the projection engine; it never mutates the presentation.
class ProjectionReceiverRepository extends ChangeNotifier {
  ProjectionReceiverRepository(this._service);
  final ProjectionReceiverService _service;
  ProjectionSnapshot? _snapshot;
  ProjectionSnapshot? get snapshot => _snapshot;
  final _laser = ValueNotifier<LaserMark?>(null);
  final _annotations = ValueNotifier<List<SlideAnnotation>>(const []);
  ValueListenable<List<SlideAnnotation>> get annotations => _annotations;
  ValueListenable<LaserMark?> get laser => _laser;
  Completer<void>? _frame;
  bool _disposed = false;
  int? _failedRevision;
  Future<void> initialize() async {
    _service.onSnapshot = receive;
    _service.currentSnapshot = () => _snapshot;
    await _service.initialize();
  }

  Future<void> receive(ProjectionSnapshot incoming, bool prepare) async {
    final current = _snapshot;
    if (current != null &&
        (incoming.instance != current.instance ||
            incoming.revision < current.revision)) {
      return;
    }
    _snapshot = incoming;
    _laser.value = incoming.showsSlide ? incoming.laser : null;
    final marks = incoming.showsSlide
        ? incoming.annotations
        : const <SlideAnnotation>[];
    if (!listEquals(_annotations.value, marks)) _annotations.value = marks;
    if (!prepare &&
        current?.revision == incoming.revision &&
        current?.appearance == incoming.appearance &&
        current?.invitationMode == incoming.invitationMode &&
        current?.invitationUrl == incoming.invitationUrl &&
        current?.whiteboardBackground == incoming.whiteboardBackground &&
        current?.whiteboardPage == incoming.whiteboardPage &&
        current?.whiteboardPageCount == incoming.whiteboardPageCount &&
        current?.whiteboardImage?.path == incoming.whiteboardImage?.path &&
        current?.whiteboardImagePlacement ==
            incoming.whiteboardImagePlacement &&
        current?.timer == incoming.timer &&
        current?.poll == incoming.poll &&
        current?.projectedQuestion == incoming.projectedQuestion) {
      return;
    }
    if (prepare) _frame = Completer<void>();
    notifyListeners();
    if (prepare) await _frame!.future.timeout(const Duration(seconds: 10));
  }

  void frameReady(int revision, {bool failed = false}) {
    if (_disposed || _snapshot?.revision != revision) return;
    if (_frame != null && !_frame!.isCompleted) _frame!.complete();
    if (failed && _failedRevision != revision) {
      _failedRevision = revision;
      unawaited(_service.imageError().catchError((Object _) {}));
    }
  }

  Future<void> command(String command) => _service.command(command);
  @override
  void dispose() {
    _disposed = true;
    _service.onSnapshot = null;
    _service.currentSnapshot = null;
    _laser.dispose();
    _annotations.dispose();
    super.dispose();
  }
}

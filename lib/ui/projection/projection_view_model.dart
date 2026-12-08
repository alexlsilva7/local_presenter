import 'package:flutter/foundation.dart';

import '../../data/repositories/projection/projection_receiver_repository.dart';
import '../../domain/entities/laser.dart';
import '../../domain/entities/slide_annotation.dart';
import '../../domain/entities/projection.dart';

class ProjectionViewModel extends ChangeNotifier {
  ProjectionViewModel(this._repository) {
    _repository.addListener(notifyListeners);
  }
  final ProjectionReceiverRepository _repository;
  ProjectionSnapshot? get snapshot => _repository.snapshot;
  ValueListenable<LaserMark?> get laser => _repository.laser;
  ValueListenable<List<SlideAnnotation>> get annotations =>
      _repository.annotations;
  Future<void> initialize() => _repository.initialize();
  void frameReady(int revision, {bool failed = false}) =>
      _repository.frameReady(revision, failed: failed);
  Future<void> command(String command) async {
    try {
      await _repository.command(command);
    } catch (_) {
      /* Owner may be shutting down. */
    }
  }

  @override
  void dispose() {
    _repository.removeListener(notifyListeners);
    _repository.dispose();
    super.dispose();
  }
}

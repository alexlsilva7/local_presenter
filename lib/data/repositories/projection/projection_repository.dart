import 'package:flutter/foundation.dart';
import 'package:result_dart/result_dart.dart';

import '../../../domain/entities/projection.dart';

abstract interface class ProjectionRepository implements Listenable {
  List<ProjectionMonitor> get monitors;
  String? get selectedMonitorId;
  bool get isOpen;
  bool get busy;
  String? get warning;
  set onToggleInvitation(VoidCallback? callback);
  void setInvitation({required ProjectionInvitationMode mode, String? url});
  Future<void> initialize();
  Future<void> refreshMonitors();
  AsyncResult<Unit> selectMonitor(String id);
  AsyncResult<Unit> open();
  AsyncResult<Unit> close();
  Future<void> shutdown();
}

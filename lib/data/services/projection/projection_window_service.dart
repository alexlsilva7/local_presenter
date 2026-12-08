import 'package:flutter/foundation.dart';

import '../../../domain/entities/projection.dart';

abstract class ProjectionWindowService extends ChangeNotifier {
  List<ProjectionMonitor> get monitors;
  String? get selectedMonitorId;
  bool get isOpen;
  String? get warning;
  void Function(String command)? onCommand;
  void Function(String message)? onError;
  Future<void> initialize();
  Future<void> refreshMonitors();
  Future<void> selectMonitor(String id);
  Future<void> open(ProjectionSnapshot snapshot);
  Future<void> send(ProjectionSnapshot snapshot);
  Future<void> close();
  Future<void> shutdown();
}

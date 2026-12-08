import 'package:flutter/foundation.dart';

import '../../../domain/entities/classroom_tools.dart';
import '../../../domain/entities/viewer_snapshot.dart';
import '../../../domain/entities/laser.dart';
import '../../../domain/entities/slide_annotation.dart';

abstract interface class ViewerRepository implements Listenable {
  ViewerSnapshot? get snapshot;
  ValueListenable<LaserMark?> get laser;
  ValueListenable<Map<String, List<SlideAnnotation>>> get annotations;
  ValueListenable<ClassroomSnapshot> get classroom;
  bool get connected;
  Future<void> connect();
  void votePoll({
    required String pollId,
    required int optionIndex,
    required String voterId,
  });
  void submitQuestion({
    required String text,
    String authorName = '',
    required String studentId,
    int? slideNumber,
  });
  void toggleQuestionUpvote({
    required String questionId,
    required String studentId,
  });
  void setHandRaised({
    required bool raised,
    String name = '',
    required String studentId,
  });
}

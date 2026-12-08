import 'package:flutter/foundation.dart';

import '../../../domain/entities/classroom_tools.dart';
import '../../../domain/entities/viewer_snapshot.dart';
import '../../services/viewer/audience_snapshot_decoder.dart';
import '../../../domain/entities/laser.dart';
import '../../../domain/entities/slide_annotation.dart';
import '../../services/viewer/viewer_connection_service.dart';
import 'viewer_repository.dart';

class ViewerRepositoryImpl extends ChangeNotifier implements ViewerRepository {
  ViewerRepositoryImpl(this._connection) {
    _connection.addListener(_changed);
    _connection.onLaser = _receiveLaser;
    _connection.onAnnotations = _receiveAnnotations;
    _connection.onClassroom = _receiveClassroom;
  }
  final ViewerConnectionService _connection;
  ViewerSnapshot? _snapshot;
  final _laser = ValueNotifier<LaserMark?>(null);
  @override
  ValueListenable<LaserMark?> get laser => _laser;

  Map<String, List<SlideAnnotation>> _confirmedAnnotations = const {};
  final _annotations = ValueNotifier<Map<String, List<SlideAnnotation>>>(
    const {},
  );
  @override
  ValueListenable<Map<String, List<SlideAnnotation>>> get annotations =>
      _annotations;

  final _classroom = ValueNotifier<ClassroomSnapshot>(ClassroomSnapshot.empty);
  @override
  ValueListenable<ClassroomSnapshot> get classroom => _classroom;

  void _receiveClassroom(Map<String, dynamic> message) {
    final snapshot = _snapshot;
    if (snapshot == null ||
        snapshot.status != 'presenting' ||
        snapshot.instance != message['instance']) {
      return;
    }
    _classroom.value = ClassroomSnapshot.fromJson(message['classroom']);
  }

  void _receiveAnnotations(Map<String, dynamic> message) {
    final snapshot = _snapshot;
    final url = message['url'];
    if (snapshot == null ||
        snapshot.status != 'presenting' ||
        snapshot.isBlack ||
        snapshot.instance != message['instance'] ||
        snapshot.revision != message['revision'] ||
        url is! String ||
        !(snapshot.isWhiteboard
            ? isWhiteboardFrame(url)
            : url.startsWith('/slides/${snapshot.version}/'))) {
      return;
    }
    if (message.containsKey('marks')) {
      _confirmedAnnotations = Map.unmodifiable({
        ..._confirmedAnnotations,
        url: annotationsFromJson(message['marks']),
      });
    }
    _showAnnotations(url, message['draft'], message['replaceIndex']);
  }

  void _showAnnotations(Object? url, Object? draft, [Object? replaceIndex]) {
    final marks = _confirmedAnnotations[url] ?? const <SlideAnnotation>[];
    final preview = draft == null ? null : SlideAnnotation.fromJson(draft);
    _annotations.value = Map.unmodifiable({
      ..._confirmedAnnotations,
      if (url is String && preview != null)
        url: [
          for (final (index, mark) in marks.indexed)
            index == replaceIndex ? preview : mark,
          if (replaceIndex == null) preview,
        ],
    });
  }

  @override
  ViewerSnapshot? get snapshot => _snapshot;
  @override
  bool get connected => _connection.connected;
  void _receiveLaser(LaserUpdate update) {
    final snapshot = _snapshot;
    if (snapshot != null &&
        snapshot.status == 'presenting' &&
        !snapshot.isBlack &&
        snapshot.instance == update.instance &&
        snapshot.revision == update.revision) {
      _laser.value = update.mark;
    }
  }

  void _changed() {
    if (!connected) _laser.value = null;
    final data = _connection.message;
    if (connected && data != null) {
      try {
        final next = AudienceSnapshotDecoder.decode(data);
        if (_snapshot == null ||
            next.instance != _snapshot!.instance ||
            next.revision >= _snapshot!.revision) {
          _laser.value = null;
          final annotations = data['annotations'];
          _confirmedAnnotations = Map.unmodifiable({
            if (annotations is Map<String, dynamic>)
              for (final entry in annotations.entries)
                entry.key: annotationsFromJson(entry.value),
          });
          final draft = data['annotationDraft'];
          if (draft is Map<String, dynamic>) {
            _showAnnotations(
              draft['url'],
              draft['draft'],
              draft['replaceIndex'],
            );
          } else {
            _showAnnotations(null, null);
          }
          _snapshot = next;
          _classroom.value = next.status == 'presenting'
              ? next.classroom
              : ClassroomSnapshot.empty;
        }
      } catch (error) {
        debugPrint('Ignoring invalid presentation: $error');
      }
    }
    notifyListeners();
  }

  @override
  Future<void> connect() => _connection.connect();

  @override
  void votePoll({
    required String pollId,
    required int optionIndex,
    required String voterId,
  }) => _connection.sendPollVote(
    pollId: pollId,
    optionIndex: optionIndex,
    voterId: voterId,
  );

  @override
  void submitQuestion({
    required String text,
    String authorName = '',
    required String studentId,
    int? slideNumber,
  }) => _connection.sendQuestion(
    text: text,
    authorName: authorName,
    studentId: studentId,
    slideNumber: slideNumber,
  );

  @override
  void toggleQuestionUpvote({
    required String questionId,
    required String studentId,
  }) => _connection.sendQuestionUpvote(
    questionId: questionId,
    studentId: studentId,
  );

  @override
  void setHandRaised({
    required bool raised,
    String name = '',
    required String studentId,
  }) => _connection.sendHandRaise(
    raised: raised,
    name: name,
    studentId: studentId,
  );

  @override
  void dispose() {
    _connection.removeListener(_changed);
    _connection.onLaser = null;
    _connection.onAnnotations = null;
    _connection.onClassroom = null;
    _connection.dispose();
    _laser.dispose();
    _annotations.dispose();
    _classroom.dispose();
    super.dispose();
  }
}

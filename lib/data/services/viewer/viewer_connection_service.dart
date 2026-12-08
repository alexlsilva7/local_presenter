import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../../domain/entities/laser.dart';
import '../../../domain/entities/audience_protocol.dart';

class ViewerConnectionService extends ChangeNotifier {
  ViewerConnectionService(this.origin);
  final Uri origin;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _retry;
  int _attempt = 0, _generation = 0;
  bool _disposed = false, _connected = false;
  Map<String, dynamic>? _message;
  bool get connected => _connected;
  Map<String, dynamic>? get message => _message;
  ValueChanged<LaserUpdate>? onLaser;
  ValueChanged<Map<String, dynamic>>? onAnnotations;
  ValueChanged<Map<String, dynamic>>? onClassroom;
  Future<void> connect() async {
    if (_disposed) return;
    final generation = ++_generation;
    _retry?.cancel();
    await _subscription?.cancel();
    await _channel?.sink.close();
    _connected = false;
    notifyListeners();
    final uri = origin.replace(
      scheme: origin.scheme == 'https' ? 'wss' : 'ws',
      path: '/ws',
      queryParameters: const {'laser': '1', 'annotations': '1'},
      fragment: null,
    );
    try {
      final channel = WebSocketChannel.connect(uri);
      _channel = channel;
      await channel.ready.timeout(const Duration(seconds: 10));
      if (_disposed || generation != _generation) {
        await channel.sink.close();
        return;
      }
      _subscription = channel.stream.listen(
        (event) {
          if (_disposed || generation != _generation) return;
          try {
            final data = jsonDecode(event as String) as Map<String, dynamic>;
            validateAudienceProtocolVersion(data);
            if (data['type'] == 'annotations') {
              if (_connected) onAnnotations?.call(data);
              return;
            }
            if (data['type'] == 'classroom') {
              if (_connected) onClassroom?.call(data);
              return;
            }
            if (data['type'] == 'laser') {
              if (_connected) onLaser?.call(LaserUpdate.fromJson(data));
              return;
            }
            _message = data;
            _connected = true;
            _attempt = 0;
            notifyListeners();
          } catch (error) {
            debugPrint('Ignoring invalid server message: $error');
          }
        },
        onDone: () => _schedule(generation),
        onError: (Object error) => _schedule(generation),
        cancelOnError: true,
      );
    } catch (error) {
      debugPrint('Viewer connection: $error');
      _schedule(generation);
    }
  }

  void sendPollVote({
    required String pollId,
    required int optionIndex,
    required String voterId,
  }) {
    _sendViewerMessage({
      'type': 'poll_vote',
      'pollId': pollId,
      'optionIndex': optionIndex,
      'voterId': voterId,
    });
  }

  void sendQuestion({
    required String text,
    String authorName = '',
    required String studentId,
    int? slideNumber,
  }) {
    _sendViewerMessage({
      'type': 'question_submit',
      'text': text,
      if (authorName.trim().isNotEmpty) 'authorName': authorName.trim(),
      'studentId': studentId,
      if (slideNumber != null && slideNumber > 0) 'slideNumber': slideNumber,
    });
  }

  void sendQuestionUpvote({
    required String questionId,
    required String studentId,
  }) {
    _sendViewerMessage({
      'type': 'question_upvote',
      'questionId': questionId,
      'studentId': studentId,
    });
  }

  void sendHandRaise({
    required bool raised,
    String name = '',
    required String studentId,
  }) {
    _sendViewerMessage({
      'type': 'hand_raise',
      'raised': raised,
      if (name.trim().isNotEmpty) 'name': name.trim(),
      'studentId': studentId,
    });
  }

  void _sendViewerMessage(Map<String, Object?> payload) {
    if (!_connected || _disposed) return;
    try {
      _channel?.sink.add(
        jsonEncode({
          'protocolVersion': audienceProtocolVersion,
          ...payload,
        }),
      );
    } catch (error) {
      debugPrint('Failed to send viewer message: $error');
    }
  }

  void _schedule(int generation) {
    if (_disposed || generation != _generation || _retry?.isActive == true) {
      return;
    }
    _connected = false;
    notifyListeners();
    final seconds = min(12, 1 << min(_attempt++, 4));
    _retry = Timer(Duration(seconds: seconds), () => unawaited(connect()));
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _retry?.cancel();
    unawaited(_subscription?.cancel());
    unawaited(_channel?.sink.close());
    super.dispose();
  }
}

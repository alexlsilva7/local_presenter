import 'dart:math';

import 'viewer_voter_storage.dart';

const _tokenChars =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

String _generateVoterToken() {
  Random rng;
  try {
    rng = Random.secure();
  } catch (_) {
    rng = Random();
  }
  return List.generate(
    24,
    (_) => _tokenChars[rng.nextInt(_tokenChars.length)],
  ).join();
}

class MemoryViewerVoterStorage implements ViewerVoterStorage {
  String? _voterId;
  final Map<String, int> _votes = <String, int>{};
  String _studentName = '';
  Set<String> _upvotedQuestionIds = <String>{};

  @override
  String getOrCreateVoterId() => _voterId ??= _generateVoterToken();

  @override
  int? getVotedOption(String pollId) => _votes[pollId];

  @override
  void saveVotedOption(String pollId, int optionIndex) {
    _votes[pollId] = optionIndex;
  }

  @override
  String getStudentName() => _studentName;

  @override
  void saveStudentName(String name) {
    _studentName = name.trim();
  }

  @override
  Set<String> getUpvotedQuestionIds() => Set<String>.from(_upvotedQuestionIds);

  @override
  void saveUpvotedQuestionIds(Set<String> ids) {
    _upvotedQuestionIds = Set<String>.from(ids);
  }
}

ViewerVoterStorage createViewerVoterStorage() => MemoryViewerVoterStorage();

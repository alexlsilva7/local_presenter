import 'viewer_voter_storage_stub.dart'
    if (dart.library.js_interop) 'viewer_voter_storage_web.dart'
    as impl;

/// Per-session anonymous voter identity and poll vote persistence.
abstract interface class ViewerVoterStorage {
  factory ViewerVoterStorage() => impl.createViewerVoterStorage();

  /// Returns a stable 24-character random voter ID for this browser session.
  String getOrCreateVoterId();

  /// Returns the option index already voted for [pollId] in this session, if any.
  int? getVotedOption(String pollId);

  /// Records the voted [optionIndex] for [pollId] in this session.
  void saveVotedOption(String pollId, int optionIndex);

  /// Returns the optional student display name saved for this browser session.
  String getStudentName();

  /// Persists the student's optional display name for this browser session.
  void saveStudentName(String name);

  /// Returns question IDs upvoted by this student in this browser session.
  Set<String> getUpvotedQuestionIds();

  /// Persists question IDs upvoted by this student in this browser session.
  void saveUpvotedQuestionIds(Set<String> ids);
}

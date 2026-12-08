import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../domain/entities/classroom_tools.dart';
import '../../../domain/entities/lesson_clock.dart';

class ClassroomTools extends ChangeNotifier {
  ClassroomTools({LessonClock? lessonClock})
    : lessonClock = lessonClock ?? LessonClock();

  final LessonClock lessonClock;
  static const int maxSnippets = 50;
  static const int maxSnippetLength = 4000;
  static const int maxPollHistory = 20;
  static const int maxQuestions = 100;
  static const int maxQuestionsPerStudent = 20;
  static const int maxQuestionLength = 400;
  static const int maxAuthorNameLength = 40;
  static const int questionCooldownMs = 2000;
  static const int maxRaisedHands = 80;
  static const int _maxTimerMs = 24 * 60 * 60 * 1000;

  final List<SharedSnippet> _snippets = [];
  ActivityTimer? _timer;
  Timer? _finishTimer;
  QuickPoll? _poll;
  final List<QuickPoll> _pollHistory = [];
  final Map<String, int> _votesByVoter = {};
  final List<AudienceQuestion> _questions = [];
  final Map<String, Set<String>> _questionUpvoters = {};
  final Map<String, int> _questionCountByStudent = {};
  final Map<String, int> _lastQuestionAtMsByStudent = {};
  bool _questionsEnabled = true;
  final List<RaisedHand> _raisedHands = [];
  bool _handsEnabled = true;
  int _nextId = 0;
  int _timerRevision = 0;
  bool _disposed = false;

  VoidCallback? onTimerFinished;
  ValueChanged<AudienceQuestion>? onQuestionSubmitted;
  ValueChanged<RaisedHand>? onHandRaised;

  List<SharedSnippet> get snippets => List.unmodifiable(_snippets);
  ActivityTimer? get timer => _timer;
  QuickPoll? get poll => _poll;
  List<QuickPoll> get pollHistory => List.unmodifiable(_pollHistory);
  List<AudienceQuestion> get questions => List.unmodifiable(_questions);
  bool get questionsEnabled => _questionsEnabled;
  AudienceQuestion? get projectedQuestion =>
      _questions.where((q) => q.projected).firstOrNull;
  List<RaisedHand> get raisedHands => List.unmodifiable(_raisedHands);
  bool get handsEnabled => _handsEnabled;

  ClassroomSnapshot get snapshot => ClassroomSnapshot(
    snippets: List.unmodifiable(_snippets),
    timer: _timer,
    poll: _poll,
    pollHistory: List.unmodifiable(_pollHistory),
    questions: List.unmodifiable(_questions),
    questionsEnabled: _questionsEnabled,
    raisedHands: List.unmodifiable(_raisedHands),
    handsEnabled: _handsEnabled,
  );

  String _createId(String prefix) =>
      '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${++_nextId}';

  SharedSnippet? sendSnippet(String rawText) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return null;
    final content = trimmed.length > maxSnippetLength
        ? trimmed.substring(0, maxSnippetLength)
        : trimmed;
    final snippet = SharedSnippet(
      id: _createId('snippet'),
      content: content,
      url: extractSafeHttpUrl(content),
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    _snippets.insert(0, snippet);
    if (_snippets.length > maxSnippets) {
      _snippets.removeRange(maxSnippets, _snippets.length);
    }
    notifyListeners();
    return snippet;
  }

  void removeSnippet(String id) {
    final before = _snippets.length;
    _snippets.removeWhere((item) => item.id == id);
    if (_snippets.length != before) {
      notifyListeners();
    }
  }

  void clearSnippets() {
    if (_snippets.isEmpty) return;
    _snippets.clear();
    notifyListeners();
  }

  void _cancelFinishTimer() {
    _finishTimer?.cancel();
    _finishTimer = null;
  }

  void _scheduleFinishTimer(int remainingMs) {
    _cancelFinishTimer();
    if (remainingMs <= 0) {
      _finishCurrentTimer();
      return;
    }
    _finishTimer = Timer(
      Duration(milliseconds: remainingMs),
      _finishCurrentTimer,
    );
  }

  void _finishCurrentTimer() {
    _cancelFinishTimer();
    final current = _timer;
    if (_disposed || current == null || current.status != TimerStatus.running) {
      return;
    }
    _timer = ActivityTimer(
      id: current.id,
      title: current.title,
      totalSeconds: current.totalSeconds,
      remainingMs: 0,
      status: TimerStatus.finished,
      displayMode: current.displayMode,
      soundEnabled: current.soundEnabled,
      syncedAtMs: DateTime.now().millisecondsSinceEpoch,
      revision: ++_timerRevision,
    );
    if (current.soundEnabled) {
      onTimerFinished?.call();
    }
    notifyListeners();
  }

  void startTimer({
    required Duration duration,
    String title = '',
    TimerDisplayMode displayMode = TimerDisplayMode.corner,
    bool soundEnabled = true,
  }) {
    final totalMs = duration.inMilliseconds.clamp(0, _maxTimerMs);
    if (totalMs <= 0) return;
    final totalSeconds = (totalMs + 999) ~/ 1000;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _timer = ActivityTimer(
      id: _createId('timer'),
      title: title.trim(),
      totalSeconds: totalSeconds,
      remainingMs: totalMs,
      status: TimerStatus.running,
      displayMode: displayMode,
      soundEnabled: soundEnabled,
      syncedAtMs: nowMs,
      revision: ++_timerRevision,
    );
    _scheduleFinishTimer(totalMs);
    notifyListeners();
  }

  void pauseTimer() {
    final current = _timer;
    if (current == null || current.status != TimerStatus.running) return;
    _cancelFinishTimer();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final remaining = current.remainingMillisecondsAt(nowMs);
    if (remaining <= 0) {
      _finishCurrentTimer();
      return;
    }
    _timer = ActivityTimer(
      id: current.id,
      title: current.title,
      totalSeconds: current.totalSeconds,
      remainingMs: remaining,
      status: TimerStatus.paused,
      displayMode: current.displayMode,
      soundEnabled: current.soundEnabled,
      syncedAtMs: nowMs,
      revision: ++_timerRevision,
    );
    notifyListeners();
  }

  void resumeTimer() {
    final current = _timer;
    if (current == null || current.status != TimerStatus.paused) return;
    if (current.remainingMs <= 0) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _timer = ActivityTimer(
      id: current.id,
      title: current.title,
      totalSeconds: current.totalSeconds,
      remainingMs: current.remainingMs,
      status: TimerStatus.running,
      displayMode: current.displayMode,
      soundEnabled: current.soundEnabled,
      syncedAtMs: nowMs,
      revision: ++_timerRevision,
    );
    _scheduleFinishTimer(current.remainingMs);
    notifyListeners();
  }

  void toggleTimerPause() {
    final current = _timer;
    if (current == null) return;
    if (current.status == TimerStatus.running) {
      pauseTimer();
    } else if (current.status == TimerStatus.paused) {
      resumeTimer();
    }
  }

  void addTimerTime(Duration delta) {
    final current = _timer;
    if (current == null || delta.inMilliseconds == 0) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final baseRemaining = current.status == TimerStatus.finished
        ? 0
        : current.remainingMillisecondsAt(nowMs);
    final nextRemaining = (baseRemaining + delta.inMilliseconds).clamp(
      0,
      _maxTimerMs,
    );
    final nextStatus = nextRemaining <= 0
        ? TimerStatus.finished
        : current.status == TimerStatus.finished
        ? TimerStatus.running
        : current.status;
    final minTotalSeconds = (nextRemaining + 999) ~/ 1000;
    final nextTotalSeconds = minTotalSeconds > current.totalSeconds
        ? minTotalSeconds
        : current.totalSeconds;
    _cancelFinishTimer();
    _timer = ActivityTimer(
      id: current.id,
      title: current.title,
      totalSeconds: nextTotalSeconds,
      remainingMs: nextStatus == TimerStatus.finished ? 0 : nextRemaining,
      status: nextStatus,
      displayMode: current.displayMode,
      soundEnabled: current.soundEnabled,
      syncedAtMs: nowMs,
      revision: ++_timerRevision,
    );
    if (nextStatus == TimerStatus.running) {
      _scheduleFinishTimer(nextRemaining);
    } else if (nextStatus == TimerStatus.finished &&
        current.status == TimerStatus.running &&
        current.soundEnabled) {
      onTimerFinished?.call();
    }
    notifyListeners();
  }

  void setTimerDisplayMode(TimerDisplayMode mode) {
    final current = _timer;
    if (current == null || current.displayMode == mode) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final remaining = current.remainingMillisecondsAt(nowMs);
    _timer = ActivityTimer(
      id: current.id,
      title: current.title,
      totalSeconds: current.totalSeconds,
      remainingMs: remaining,
      status: current.status,
      displayMode: mode,
      soundEnabled: current.soundEnabled,
      syncedAtMs: nowMs,
      revision: ++_timerRevision,
    );
    notifyListeners();
  }

  void setTimerSoundEnabled(bool enabled) {
    final current = _timer;
    if (current == null || current.soundEnabled == enabled) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final remaining = current.remainingMillisecondsAt(nowMs);
    _timer = ActivityTimer(
      id: current.id,
      title: current.title,
      totalSeconds: current.totalSeconds,
      remainingMs: remaining,
      status: current.status,
      displayMode: current.displayMode,
      soundEnabled: enabled,
      syncedAtMs: nowMs,
      revision: ++_timerRevision,
    );
    notifyListeners();
  }

  void clearTimer() {
    if (_timer == null) return;
    _cancelFinishTimer();
    _timer = null;
    notifyListeners();
  }

  void _archivePoll(QuickPoll? poll) {
    if (poll == null) return;
    if (poll.totalVotes <= 0) return;
    final archived = poll.copyWith(
      isOpen: false,
      showResultsOnProjection: false,
    );
    _pollHistory.removeWhere((item) => item.id == archived.id);
    _pollHistory.insert(0, archived);
    if (_pollHistory.length > maxPollHistory) {
      _pollHistory.removeRange(maxPollHistory, _pollHistory.length);
    }
  }

  void _clearProjectedQuestionSilently() {
    for (var i = 0; i < _questions.length; i++) {
      if (_questions[i].projected) {
        _questions[i] = _questions[i].copyWith(projected: false);
      }
    }
  }

  void startPoll(
    PollPreset preset, {
    String question = '',
    List<String>? customOptions,
    bool allowVoteChange = false,
    bool showResultsToStudents = true,
    bool showResultsOnProjection = false,
  }) {
    final trimmed = question.trim();
    final cleanedOptions = customOptions
        ?.map((option) => option.trim())
        .where((option) => option.isNotEmpty)
        .take(8)
        .toList();
    final options = (cleanedOptions != null && cleanedOptions.length >= 2)
        ? cleanedOptions
        : preset.options;
    _archivePoll(_poll);
    if (showResultsOnProjection) {
      _clearProjectedQuestionSilently();
    }
    _votesByVoter.clear();
    _poll = QuickPoll(
      id: _createId('poll'),
      preset: preset,
      question: trimmed.isEmpty ? preset.defaultQuestion : trimmed,
      options: List.unmodifiable(options),
      counts: List.unmodifiable(List<int>.filled(options.length, 0)),
      isOpen: true,
      showResultsOnProjection: showResultsOnProjection,
      allowVoteChange: allowVoteChange,
      showResultsToStudents: showResultsToStudents,
    );
    notifyListeners();
  }

  void resetPollVotes() {
    final current = _poll;
    if (current == null) return;
    _archivePoll(current);
    _votesByVoter.clear();
    _poll = current.copyWith(
      id: _createId('poll'),
      counts: List.unmodifiable(List<int>.filled(current.options.length, 0)),
      isOpen: true,
    );
    notifyListeners();
  }

  void relaunchPoll(QuickPoll entry) {
    startPoll(
      entry.preset,
      question: entry.question,
      customOptions: entry.options,
      allowVoteChange: entry.allowVoteChange,
      showResultsToStudents: entry.showResultsToStudents,
      showResultsOnProjection: false,
    );
  }

  void clearPollHistory() {
    if (_pollHistory.isEmpty) return;
    _pollHistory.clear();
    notifyListeners();
  }

  bool recordVote({
    required String pollId,
    required int optionIndex,
    required String voterId,
  }) {
    final current = _poll;
    final trimmedVoter = voterId.trim();
    if (current == null ||
        !current.isOpen ||
        current.id != pollId ||
        optionIndex < 0 ||
        optionIndex >= current.options.length ||
        trimmedVoter.isEmpty ||
        voterId.length > 128) {
      return false;
    }
    if (_votesByVoter.containsKey(trimmedVoter)) {
      if (!current.allowVoteChange) return false;
      final previous = _votesByVoter[trimmedVoter]!;
      if (previous == optionIndex) return true;
      final counts = current.counts.toList();
      if (previous >= 0 && previous < counts.length && counts[previous] > 0) {
        counts[previous]--;
      }
      counts[optionIndex]++;
      _votesByVoter[trimmedVoter] = optionIndex;
      _poll = current.copyWith(counts: List.unmodifiable(counts));
      notifyListeners();
      return true;
    }
    _votesByVoter[trimmedVoter] = optionIndex;
    final counts = current.counts.toList();
    counts[optionIndex]++;
    _poll = current.copyWith(counts: List.unmodifiable(counts));
    notifyListeners();
    return true;
  }

  void setPollProjection(bool visible) {
    final current = _poll;
    if (current == null || current.showResultsOnProjection == visible) return;
    if (visible) {
      _clearProjectedQuestionSilently();
    }
    _poll = current.copyWith(showResultsOnProjection: visible);
    notifyListeners();
  }

  void togglePollProjection() {
    final current = _poll;
    if (current == null) return;
    setPollProjection(!current.showResultsOnProjection);
  }

  void setPollShowResultsToStudents(bool visible) {
    final current = _poll;
    if (current == null || current.showResultsToStudents == visible) return;
    _poll = current.copyWith(showResultsToStudents: visible);
    notifyListeners();
  }

  void togglePollShowResultsToStudents() {
    final current = _poll;
    if (current == null) return;
    setPollShowResultsToStudents(!current.showResultsToStudents);
  }

  void closePoll() {
    final current = _poll;
    if (current == null || !current.isOpen) return;
    _poll = current.copyWith(isOpen: false);
    notifyListeners();
  }

  void reopenPoll() {
    final current = _poll;
    if (current == null || current.isOpen) return;
    _poll = current.copyWith(isOpen: true);
    notifyListeners();
  }

  void clearPoll() {
    if (_poll == null && _votesByVoter.isEmpty) return;
    _archivePoll(_poll);
    _poll = null;
    _votesByVoter.clear();
    notifyListeners();
  }

  void setQuestionsEnabled(bool enabled) {
    if (_questionsEnabled == enabled) return;
    _questionsEnabled = enabled;
    notifyListeners();
  }

  AudienceQuestion? submitQuestion({
    required String text,
    String authorName = '',
    required String studentId,
    int? slideNumber,
    int? nowMs,
  }) {
    final trimmedStudent = studentId.trim();
    final trimmedText = text.trim();
    if (!_questionsEnabled ||
        trimmedText.isEmpty ||
        trimmedStudent.isEmpty ||
        studentId.length > 128) {
      return null;
    }
    final currentMs = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final lastSent = _lastQuestionAtMsByStudent[trimmedStudent];
    if (lastSent != null && currentMs - lastSent < questionCooldownMs) {
      return null;
    }
    final studentCount = _questionCountByStudent[trimmedStudent] ?? 0;
    if (studentCount >= maxQuestionsPerStudent) {
      return null;
    }
    final cleanText = trimmedText.length > maxQuestionLength
        ? trimmedText.substring(0, maxQuestionLength)
        : trimmedText;
    final trimmedAuthor = authorName.trim();
    final cleanAuthor = trimmedAuthor.length > maxAuthorNameLength
        ? trimmedAuthor.substring(0, maxAuthorNameLength)
        : trimmedAuthor;
    final validSlide = slideNumber != null && slideNumber > 0
        ? slideNumber
        : null;
    final question = AudienceQuestion(
      id: _createId('q'),
      text: cleanText,
      authorName: cleanAuthor,
      slideNumber: validSlide,
      createdAtMs: currentMs,
    );
    _lastQuestionAtMsByStudent[trimmedStudent] = currentMs;
    _questionCountByStudent[trimmedStudent] = studentCount + 1;
    _questions.insert(0, question);
    if (_questions.length > maxQuestions) {
      final removed = _questions.sublist(maxQuestions);
      _questions.removeRange(maxQuestions, _questions.length);
      for (final item in removed) {
        _questionUpvoters.remove(item.id);
      }
    }
    notifyListeners();
    onQuestionSubmitted?.call(question);
    return question;
  }

  bool toggleQuestionUpvote({
    required String questionId,
    required String studentId,
  }) {
    final trimmedStudent = studentId.trim();
    if (trimmedStudent.isEmpty || studentId.length > 128) return false;
    final index = _questions.indexWhere((q) => q.id == questionId);
    if (index == -1 || _questions[index].answered) return false;
    final upvoters = _questionUpvoters.putIfAbsent(questionId, () => <String>{});
    if (!upvoters.remove(trimmedStudent)) {
      upvoters.add(trimmedStudent);
    }
    _questions[index] = _questions[index].copyWith(upvotes: upvoters.length);
    notifyListeners();
    return true;
  }

  void toggleQuestionAnswered(String questionId) {
    final index = _questions.indexWhere((q) => q.id == questionId);
    if (index == -1) return;
    final current = _questions[index];
    final nextAnswered = !current.answered;
    _questions[index] = current.copyWith(
      answered: nextAnswered,
      projected: nextAnswered ? false : current.projected,
    );
    notifyListeners();
  }

  void toggleQuestionProjected(String questionId) {
    final index = _questions.indexWhere((q) => q.id == questionId);
    if (index == -1) return;
    final nextProjected = !_questions[index].projected;
    if (nextProjected && _poll?.showResultsOnProjection == true) {
      _poll = _poll!.copyWith(showResultsOnProjection: false);
    }
    for (var i = 0; i < _questions.length; i++) {
      final shouldProject = i == index && nextProjected;
      if (_questions[i].projected != shouldProject) {
        _questions[i] = _questions[i].copyWith(projected: shouldProject);
      }
    }
    notifyListeners();
  }

  void clearProjectedQuestion() {
    var changed = false;
    for (var i = 0; i < _questions.length; i++) {
      if (_questions[i].projected) {
        _questions[i] = _questions[i].copyWith(projected: false);
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  void removeQuestion(String questionId) {
    final before = _questions.length;
    _questions.removeWhere((q) => q.id == questionId);
    _questionUpvoters.remove(questionId);
    if (_questions.length != before) {
      notifyListeners();
    }
  }

  void clearAnsweredQuestions() {
    final before = _questions.length;
    for (final q in _questions) {
      if (q.answered) _questionUpvoters.remove(q.id);
    }
    _questions.removeWhere((q) => q.answered);
    if (_questions.length != before) {
      notifyListeners();
    }
  }

  void clearQuestions() {
    if (_questions.isEmpty && _questionUpvoters.isEmpty) return;
    _questions.clear();
    _questionUpvoters.clear();
    _questionCountByStudent.clear();
    _lastQuestionAtMsByStudent.clear();
    notifyListeners();
  }

  void setHandsEnabled(bool enabled) {
    if (_handsEnabled == enabled) return;
    _handsEnabled = enabled;
    notifyListeners();
  }

  bool setHandRaised({
    required String studentId,
    required bool raised,
    String name = '',
    int? nowMs,
  }) {
    final trimmedStudent = studentId.trim();
    if (trimmedStudent.isEmpty || studentId.length > 128) return false;
    final ownerTag = studentPublicTag(trimmedStudent);
    final existingIndex = _raisedHands.indexWhere(
      (hand) => hand.ownerTag == ownerTag,
    );
    if (!raised) {
      if (existingIndex == -1) return false;
      _raisedHands.removeAt(existingIndex);
      notifyListeners();
      return true;
    }
    if (!_handsEnabled) return false;
    final trimmedName = name.trim();
    final cleanName = trimmedName.length > maxAuthorNameLength
        ? trimmedName.substring(0, maxAuthorNameLength)
        : trimmedName;
    if (existingIndex != -1) {
      final existing = _raisedHands[existingIndex];
      if (existing.name == cleanName) return true;
      _raisedHands[existingIndex] = existing.copyWith(name: cleanName);
      notifyListeners();
      return true;
    }
    if (_raisedHands.length >= maxRaisedHands) return false;
    final hand = RaisedHand(
      id: _createId('hand'),
      ownerTag: ownerTag,
      name: cleanName,
      raisedAtMs: nowMs ?? DateTime.now().millisecondsSinceEpoch,
    );
    _raisedHands.add(hand);
    notifyListeners();
    onHandRaised?.call(hand);
    return true;
  }

  void toggleHandCalled(String handId) {
    final index = _raisedHands.indexWhere((hand) => hand.id == handId);
    if (index == -1) return;
    final nextCalled = !_raisedHands[index].called;
    for (var i = 0; i < _raisedHands.length; i++) {
      final shouldCall = i == index && nextCalled;
      if (_raisedHands[i].called != shouldCall) {
        _raisedHands[i] = _raisedHands[i].copyWith(called: shouldCall);
      }
    }
    notifyListeners();
  }

  void lowerHand(String handId) {
    final before = _raisedHands.length;
    _raisedHands.removeWhere((hand) => hand.id == handId);
    if (_raisedHands.length != before) {
      notifyListeners();
    }
  }

  void lowerAllHands() {
    if (_raisedHands.isEmpty) return;
    _raisedHands.clear();
    notifyListeners();
  }

  void reset() {
    final hadState =
        _snippets.isNotEmpty ||
        _timer != null ||
        _poll != null ||
        _pollHistory.isNotEmpty ||
        _votesByVoter.isNotEmpty ||
        _questions.isNotEmpty ||
        _raisedHands.isNotEmpty ||
        !_questionsEnabled ||
        !_handsEnabled;
    _cancelFinishTimer();
    _snippets.clear();
    _timer = null;
    _poll = null;
    _pollHistory.clear();
    _votesByVoter.clear();
    _questions.clear();
    _questionUpvoters.clear();
    _questionCountByStudent.clear();
    _lastQuestionAtMsByStudent.clear();
    _questionsEnabled = true;
    _raisedHands.clear();
    _handsEnabled = true;
    if (hadState && !_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelFinishTimer();
    _snippets.clear();
    _timer = null;
    _poll = null;
    _pollHistory.clear();
    _votesByVoter.clear();
    _questions.clear();
    _questionUpvoters.clear();
    _questionCountByStudent.clear();
    _lastQuestionAtMsByStudent.clear();
    _raisedHands.clear();
    onTimerFinished = null;
    onQuestionSubmitted = null;
    onHandRaised = null;
    lessonClock.dispose();
    super.dispose();
  }
}

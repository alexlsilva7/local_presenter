import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show listEquals;

/// Computes a non-reversible short public tag for a student session ID so
/// clients can recognize their own raised hand without exposing raw tokens.
String studentPublicTag(String studentId) {
  final digest = sha256.convert(
    utf8.encode('apresentaqui:student:${studentId.trim()}'),
  );
  return digest.toString().substring(0, 16);
}

final _urlCandidatePattern = RegExp(
  r'''(?:^|[\s(\[<"'])((?:https?://|www\.)[^\s<>"{}|\\^`\[\]]+)''',
  caseSensitive: false,
);

String _trimTrailingUrlPunctuation(String raw) {
  var value = raw;
  while (value.isNotEmpty) {
    final last = value[value.length - 1];
    if ('.,;:!?\'"\u201d\u2019>]}'.contains(last)) {
      value = value.substring(0, value.length - 1);
      continue;
    }
    if (last == ')') {
      final opens = '('.allMatches(value).length;
      final closes = ')'.allMatches(value).length;
      if (closes > opens) {
        value = value.substring(0, value.length - 1);
        continue;
      }
    }
    break;
  }
  return value;
}

/// Validates and normalizes a single http/https URL. Returns null for any other
/// scheme (such as javascript:, data:, file:) or invalid host.
String? validateSafeHttpUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed.contains(RegExp(r'\s'))) return null;
  final normalized = trimmed.toLowerCase().startsWith('www.')
      ? 'https://$trimmed'
      : trimmed;
  final uri = Uri.tryParse(normalized);
  if (uri == null || !uri.hasScheme) return null;
  if (uri.scheme != 'http' && uri.scheme != 'https') return null;
  final host = uri.host;
  if (host.isEmpty) return null;
  if (host != 'localhost' && !host.contains('.') && !host.contains(':')) {
    return null;
  }
  return uri.toString();
}

/// Extracts the first safe http/https URL from [text], normalizing leading
/// `www.` links to `https://`. Rejects unsafe schemes like `javascript:`,
/// `data:`, and `file:`.
String? extractSafeHttpUrl(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  final direct = validateSafeHttpUrl(trimmed);
  if (direct != null) return direct;
  for (final match in _urlCandidatePattern.allMatches(trimmed)) {
    final group = match.group(1);
    if (group == null) continue;
    final cleaned = _trimTrailingUrlPunctuation(group);
    final safe = validateSafeHttpUrl(cleaned);
    if (safe != null) return safe;
  }
  return null;
}

class SharedSnippet {
  const SharedSnippet({
    required this.id,
    required this.content,
    this.url,
    required this.createdAtMs,
  });

  final String id;
  final String content;
  final String? url;
  final int createdAtMs;

  bool get isLink => url != null;

  Map<String, Object?> toJson() => {
    'id': id,
    'content': content,
    if (url != null) 'url': url,
    'createdAtMs': createdAtMs,
  };

  static SharedSnippet fromJson(Object? value) {
    if (value is! Map) {
      throw const FormatException('Item compartilhado inválido.');
    }
    final id = value['id'];
    final content = value['content'];
    final createdAtMs = value['createdAtMs'];
    if (id is! String ||
        id.isEmpty ||
        content is! String ||
        content.isEmpty ||
        createdAtMs is! int) {
      throw const FormatException('Item compartilhado inválido.');
    }
    final rawUrl = value['url'];
    final safeUrl = rawUrl is String ? validateSafeHttpUrl(rawUrl) : null;
    return SharedSnippet(
      id: id,
      content: content,
      url: safeUrl,
      createdAtMs: createdAtMs,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SharedSnippet &&
      id == other.id &&
      content == other.content &&
      url == other.url &&
      createdAtMs == other.createdAtMs;

  @override
  int get hashCode => Object.hash(id, content, url, createdAtMs);
}

enum TimerDisplayMode {
  corner,
  fullscreen;

  static TimerDisplayMode fromId(Object? value) =>
      values.where((mode) => mode.name == value).firstOrNull ??
      TimerDisplayMode.corner;
}

enum TimerStatus {
  running,
  paused,
  finished;

  static TimerStatus fromId(Object? value) =>
      values.where((status) => status.name == value).firstOrNull ??
      TimerStatus.paused;
}

class ActivityTimer {
  const ActivityTimer({
    required this.id,
    this.title = '',
    required this.totalSeconds,
    required this.remainingMs,
    required this.status,
    required this.displayMode,
    required this.soundEnabled,
    required this.syncedAtMs,
    this.revision = 0,
  });

  final String id;
  final String title;
  final int totalSeconds;
  final int remainingMs;
  final TimerStatus status;
  final TimerDisplayMode displayMode;
  final bool soundEnabled;
  final int syncedAtMs;
  final int revision;

  int remainingMillisecondsAt(int nowMs) {
    final maxMs = totalSeconds * 1000;
    if (status == TimerStatus.finished) return 0;
    if (status == TimerStatus.running) {
      final elapsed = nowMs - syncedAtMs;
      final effectiveElapsed = elapsed < 0 ? 0 : elapsed;
      return (remainingMs - effectiveElapsed).clamp(0, maxMs);
    }
    return remainingMs.clamp(0, maxMs);
  }

  int get currentRemainingMs =>
      remainingMillisecondsAt(DateTime.now().millisecondsSinceEpoch);

  bool get isExpired =>
      status == TimerStatus.finished || currentRemainingMs <= 0;

  double progressAt([int? nowMs]) {
    final totalMs = totalSeconds * 1000;
    if (totalMs <= 0) return 0;
    final ms = remainingMillisecondsAt(
      nowMs ?? DateTime.now().millisecondsSinceEpoch,
    );
    return (ms / totalMs).clamp(0.0, 1.0);
  }

  String formattedRemaining([int? nowMs]) {
    final ms = remainingMillisecondsAt(
      nowMs ?? DateTime.now().millisecondsSinceEpoch,
    );
    final totalSec = ms <= 0 ? 0 : (ms + 999) ~/ 1000;
    final hours = totalSec ~/ 3600;
    final minutes = (totalSec % 3600) ~/ 60;
    final seconds = totalSec % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
  }

  Map<String, Object?> toJson({int? nowMs}) {
    final liveRemaining = remainingMillisecondsAt(
      nowMs ?? DateTime.now().millisecondsSinceEpoch,
    );
    final effectiveStatus =
        status == TimerStatus.running && liveRemaining <= 0
        ? TimerStatus.finished
        : status;
    return {
      'id': id,
      'title': title,
      'totalSeconds': totalSeconds,
      'remainingMs': effectiveStatus == TimerStatus.finished
          ? 0
          : liveRemaining,
      'status': effectiveStatus.name,
      'displayMode': displayMode.name,
      'soundEnabled': soundEnabled,
      'revision': revision,
    };
  }

  static ActivityTimer? fromJson(Object? value) {
    if (value == null || value is! Map) return null;
    final id = value['id'];
    final totalSeconds = value['totalSeconds'];
    final remainingMs = value['remainingMs'];
    if (id is! String ||
        id.isEmpty ||
        totalSeconds is! int ||
        totalSeconds <= 0 ||
        remainingMs is! int) {
      return null;
    }
    final status = TimerStatus.fromId(value['status']);
    final clampedRemaining = status == TimerStatus.finished
        ? 0
        : remainingMs.clamp(0, totalSeconds * 1000);
    return ActivityTimer(
      id: id,
      title: value['title'] is String ? value['title'] as String : '',
      totalSeconds: totalSeconds,
      remainingMs: clampedRemaining,
      status: status,
      displayMode: TimerDisplayMode.fromId(value['displayMode']),
      soundEnabled: value['soundEnabled'] as bool? ?? true,
      syncedAtMs: DateTime.now().millisecondsSinceEpoch,
      revision: value['revision'] is int ? value['revision'] as int : 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ActivityTimer &&
      id == other.id &&
      title == other.title &&
      totalSeconds == other.totalSeconds &&
      status == other.status &&
      displayMode == other.displayMode &&
      soundEnabled == other.soundEnabled &&
      revision == other.revision &&
      (status == TimerStatus.running || remainingMs == other.remainingMs);

  @override
  int get hashCode => Object.hash(
    id,
    title,
    totalSeconds,
    status,
    displayMode,
    soundEnabled,
    revision,
    status == TimerStatus.running ? 0 : remainingMs,
  );
}

enum PollPreset {
  yesNo(
    label: 'Sim / Não',
    defaultQuestion: 'Sim ou Não?',
    options: ['Sim', 'Não'],
  ),
  abcd(
    label: 'A / B / C / D',
    defaultQuestion: 'Qual alternativa?',
    options: ['A', 'B', 'C', 'D'],
  ),
  pulse(
    label: 'Entendi / Dúvida / Mais devagar',
    defaultQuestion: 'Como está o ritmo da aula?',
    options: ['Entendi', 'Dúvida', 'Mais devagar'],
  ),
  custom(
    label: 'Personalizada',
    defaultQuestion: 'Enquete',
    options: ['Opção 1', 'Opção 2'],
  );

  const PollPreset({
    required this.label,
    required this.defaultQuestion,
    required this.options,
  });

  final String label;
  final String defaultQuestion;
  final List<String> options;

  static PollPreset fromId(Object? value) =>
      values.where((preset) => preset.name == value).firstOrNull ??
      PollPreset.yesNo;
}

class QuickPoll {
  const QuickPoll({
    required this.id,
    required this.preset,
    required this.question,
    required this.options,
    required this.counts,
    required this.isOpen,
    required this.showResultsOnProjection,
    this.allowVoteChange = false,
    this.showResultsToStudents = true,
  });

  final String id;
  final PollPreset preset;
  final String question;
  final List<String> options;
  final List<int> counts;
  final bool isOpen;
  final bool showResultsOnProjection;
  final bool allowVoteChange;
  final bool showResultsToStudents;

  int get totalVotes => counts.fold(0, (sum, c) => sum + c);

  double fractionFor(int index) {
    if (index < 0 || index >= counts.length) return 0;
    final total = totalVotes;
    return total == 0 ? 0 : counts[index] / total;
  }

  QuickPoll copyWith({
    String? id,
    PollPreset? preset,
    String? question,
    List<String>? options,
    List<int>? counts,
    bool? isOpen,
    bool? showResultsOnProjection,
    bool? allowVoteChange,
    bool? showResultsToStudents,
  }) => QuickPoll(
    id: id ?? this.id,
    preset: preset ?? this.preset,
    question: question ?? this.question,
    options: options ?? this.options,
    counts: counts ?? this.counts,
    isOpen: isOpen ?? this.isOpen,
    showResultsOnProjection:
        showResultsOnProjection ?? this.showResultsOnProjection,
    allowVoteChange: allowVoteChange ?? this.allowVoteChange,
    showResultsToStudents:
        showResultsToStudents ?? this.showResultsToStudents,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'preset': preset.name,
    'question': question,
    'options': options,
    'counts': counts,
    'isOpen': isOpen,
    'showResultsOnProjection': showResultsOnProjection,
    'allowVoteChange': allowVoteChange,
    'showResultsToStudents': showResultsToStudents,
  };

  static QuickPoll? fromJson(Object? value) {
    if (value == null || value is! Map) return null;
    final id = value['id'];
    final question = value['question'];
    final rawOptions = value['options'];
    final rawCounts = value['counts'];
    if (id is! String ||
        id.isEmpty ||
        question is! String ||
        rawOptions is! List ||
        rawOptions.isEmpty ||
        rawCounts is! List ||
        rawCounts.length != rawOptions.length) {
      return null;
    }
    final options = <String>[];
    for (final option in rawOptions) {
      if (option is! String || option.isEmpty) return null;
      options.add(option);
    }
    final counts = <int>[];
    for (final count in rawCounts) {
      if (count is! int || count < 0) return null;
      counts.add(count);
    }
    return QuickPoll(
      id: id,
      preset: PollPreset.fromId(value['preset']),
      question: question,
      options: List.unmodifiable(options),
      counts: List.unmodifiable(counts),
      isOpen: value['isOpen'] as bool? ?? false,
      showResultsOnProjection:
          value['showResultsOnProjection'] as bool? ?? false,
      allowVoteChange: value['allowVoteChange'] as bool? ?? false,
      showResultsToStudents: value['showResultsToStudents'] as bool? ?? true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is QuickPoll &&
      id == other.id &&
      preset == other.preset &&
      question == other.question &&
      listEquals(options, other.options) &&
      listEquals(counts, other.counts) &&
      isOpen == other.isOpen &&
      showResultsOnProjection == other.showResultsOnProjection &&
      allowVoteChange == other.allowVoteChange &&
      showResultsToStudents == other.showResultsToStudents;

  @override
  int get hashCode => Object.hash(
    id,
    preset,
    question,
    Object.hashAll(options),
    Object.hashAll(counts),
    isOpen,
    showResultsOnProjection,
    allowVoteChange,
    showResultsToStudents,
  );
}

class AudienceQuestion {
  const AudienceQuestion({
    required this.id,
    required this.text,
    this.authorName = '',
    this.slideNumber,
    required this.createdAtMs,
    this.upvotes = 0,
    this.answered = false,
    this.projected = false,
  });

  final String id;
  final String text;
  final String authorName;
  final int? slideNumber;
  final int createdAtMs;
  final int upvotes;
  final bool answered;
  final bool projected;

  bool get isAnonymous => authorName.trim().isEmpty;

  AudienceQuestion copyWith({
    String? id,
    String? text,
    String? authorName,
    int? slideNumber,
    int? createdAtMs,
    int? upvotes,
    bool? answered,
    bool? projected,
  }) => AudienceQuestion(
    id: id ?? this.id,
    text: text ?? this.text,
    authorName: authorName ?? this.authorName,
    slideNumber: slideNumber ?? this.slideNumber,
    createdAtMs: createdAtMs ?? this.createdAtMs,
    upvotes: upvotes ?? this.upvotes,
    answered: answered ?? this.answered,
    projected: projected ?? this.projected,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'text': text,
    if (authorName.isNotEmpty) 'authorName': authorName,
    if (slideNumber != null) 'slideNumber': slideNumber,
    'createdAtMs': createdAtMs,
    'upvotes': upvotes,
    'answered': answered,
    'projected': projected,
  };

  static AudienceQuestion? fromJson(Object? value) {
    if (value == null || value is! Map) return null;
    final id = value['id'];
    final text = value['text'];
    final createdAtMs = value['createdAtMs'];
    if (id is! String ||
        id.isEmpty ||
        text is! String ||
        text.trim().isEmpty ||
        createdAtMs is! int) {
      return null;
    }
    final rawAuthor = value['authorName'];
    final rawSlide = value['slideNumber'];
    final rawUpvotes = value['upvotes'];
    return AudienceQuestion(
      id: id,
      text: text,
      authorName: rawAuthor is String ? rawAuthor : '',
      slideNumber: rawSlide is int && rawSlide > 0 ? rawSlide : null,
      createdAtMs: createdAtMs,
      upvotes: rawUpvotes is int && rawUpvotes >= 0 ? rawUpvotes : 0,
      answered: value['answered'] as bool? ?? false,
      projected: value['projected'] as bool? ?? false,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AudienceQuestion &&
      id == other.id &&
      text == other.text &&
      authorName == other.authorName &&
      slideNumber == other.slideNumber &&
      createdAtMs == other.createdAtMs &&
      upvotes == other.upvotes &&
      answered == other.answered &&
      projected == other.projected;

  @override
  int get hashCode => Object.hash(
    id,
    text,
    authorName,
    slideNumber,
    createdAtMs,
    upvotes,
    answered,
    projected,
  );
}

class RaisedHand {
  const RaisedHand({
    required this.id,
    required this.ownerTag,
    this.name = '',
    required this.raisedAtMs,
    this.called = false,
  });

  final String id;
  final String ownerTag;
  final String name;
  final int raisedAtMs;
  final bool called;

  String get displayName => name.trim().isEmpty ? 'Aluno' : name.trim();

  RaisedHand copyWith({
    String? id,
    String? ownerTag,
    String? name,
    int? raisedAtMs,
    bool? called,
  }) => RaisedHand(
    id: id ?? this.id,
    ownerTag: ownerTag ?? this.ownerTag,
    name: name ?? this.name,
    raisedAtMs: raisedAtMs ?? this.raisedAtMs,
    called: called ?? this.called,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'ownerTag': ownerTag,
    if (name.isNotEmpty) 'name': name,
    'raisedAtMs': raisedAtMs,
    'called': called,
  };

  static RaisedHand? fromJson(Object? value) {
    if (value == null || value is! Map) return null;
    final id = value['id'];
    final ownerTag = value['ownerTag'];
    final raisedAtMs = value['raisedAtMs'];
    if (id is! String ||
        id.isEmpty ||
        ownerTag is! String ||
        ownerTag.isEmpty ||
        raisedAtMs is! int) {
      return null;
    }
    final rawName = value['name'];
    return RaisedHand(
      id: id,
      ownerTag: ownerTag,
      name: rawName is String ? rawName : '',
      raisedAtMs: raisedAtMs,
      called: value['called'] as bool? ?? false,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RaisedHand &&
      id == other.id &&
      ownerTag == other.ownerTag &&
      name == other.name &&
      raisedAtMs == other.raisedAtMs &&
      called == other.called;

  @override
  int get hashCode => Object.hash(id, ownerTag, name, raisedAtMs, called);
}

class ClassroomSnapshot {
  const ClassroomSnapshot({
    this.snippets = const [],
    this.timer,
    this.poll,
    this.pollHistory = const [],
    this.questions = const [],
    this.questionsEnabled = true,
    this.raisedHands = const [],
    this.handsEnabled = true,
  });

  static const empty = ClassroomSnapshot();

  final List<SharedSnippet> snippets;
  final ActivityTimer? timer;
  final QuickPoll? poll;
  final List<QuickPoll> pollHistory;
  final List<AudienceQuestion> questions;
  final bool questionsEnabled;
  final List<RaisedHand> raisedHands;
  final bool handsEnabled;

  int get pendingQuestionCount =>
      questions.where((question) => !question.answered).length;

  AudienceQuestion? get projectedQuestion =>
      questions.where((question) => question.projected).firstOrNull;

  int get raisedHandCount => raisedHands.length;

  int get attentionCount => pendingQuestionCount + raisedHandCount;

  bool get isEmpty =>
      snippets.isEmpty &&
      timer == null &&
      poll == null &&
      questions.isEmpty &&
      raisedHands.isEmpty;

  Map<String, Object?> toJson({int? nowMs}) => {
    'snippets': [for (final snippet in snippets) snippet.toJson()],
    'timer': timer?.toJson(nowMs: nowMs),
    'poll': poll?.toJson(),
    'questions': [for (final question in questions) question.toJson()],
    'questionsEnabled': questionsEnabled,
    'raisedHands': [for (final hand in raisedHands) hand.toJson()],
    'handsEnabled': handsEnabled,
  };

  static ClassroomSnapshot fromJson(Object? value) {
    if (value is! Map) return ClassroomSnapshot.empty;
    final rawSnippets = value['snippets'];
    final snippets = <SharedSnippet>[];
    if (rawSnippets is List) {
      for (final item in rawSnippets) {
        try {
          snippets.add(SharedSnippet.fromJson(item));
        } on FormatException {
          // Ignore malformed snippet entries safely.
        }
      }
    }
    final rawQuestions = value['questions'];
    final questions = <AudienceQuestion>[];
    if (rawQuestions is List) {
      for (final item in rawQuestions) {
        final parsed = AudienceQuestion.fromJson(item);
        if (parsed != null) questions.add(parsed);
      }
    }
    final rawHands = value['raisedHands'];
    final raisedHands = <RaisedHand>[];
    if (rawHands is List) {
      for (final item in rawHands) {
        final parsed = RaisedHand.fromJson(item);
        if (parsed != null) raisedHands.add(parsed);
      }
    }
    return ClassroomSnapshot(
      snippets: List.unmodifiable(snippets),
      timer: ActivityTimer.fromJson(value['timer']),
      poll: QuickPoll.fromJson(value['poll']),
      questions: List.unmodifiable(questions),
      questionsEnabled: value['questionsEnabled'] as bool? ?? true,
      raisedHands: List.unmodifiable(raisedHands),
      handsEnabled: value['handsEnabled'] as bool? ?? true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ClassroomSnapshot &&
      listEquals(snippets, other.snippets) &&
      timer == other.timer &&
      poll == other.poll &&
      listEquals(pollHistory, other.pollHistory) &&
      listEquals(questions, other.questions) &&
      questionsEnabled == other.questionsEnabled &&
      listEquals(raisedHands, other.raisedHands) &&
      handsEnabled == other.handsEnabled;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(snippets),
    timer,
    poll,
    Object.hashAll(pollHistory),
    Object.hashAll(questions),
    questionsEnabled,
    Object.hashAll(raisedHands),
    handsEnabled,
  );
}

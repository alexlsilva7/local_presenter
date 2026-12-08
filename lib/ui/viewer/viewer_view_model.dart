import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../data/repositories/viewer/viewer_repository.dart';
import '../../data/services/viewer/viewer_web_platform.dart';
import '../../domain/entities/audience_navigation.dart';
import '../../domain/entities/classroom_tools.dart';
import '../../domain/entities/laser.dart';
import '../../domain/entities/slide_annotation.dart';
import '../../domain/entities/viewer_snapshot.dart';
import 'widgets/viewer_voter_storage.dart';

class ViewerViewModel extends ChangeNotifier {
  ViewerViewModel(
    this._repository, {
    ViewerWebPlatform? platform,
    ViewerVoterStorage? voterStorage,
  }) : _platform = platform ?? createViewerWebPlatform(),
       _voterStorage = voterStorage ?? ViewerVoterStorage() {
    _voterId = _voterStorage.getOrCreateVoterId();
    _studentTag = studentPublicTag(_voterId);
    _studentName = _voterStorage.getStudentName();
    _upvotedQuestionIds.addAll(_voterStorage.getUpvotedQuestionIds());
    _repository.addListener(_changed);
    _repository.classroom.addListener(_classroomChanged);
    _changed();
  }

  final ViewerRepository _repository;
  final ViewerWebPlatform _platform;
  final ViewerVoterStorage _voterStorage;
  late final String _voterId;
  late final String _studentTag;
  String _studentName = '';
  final Set<String> _upvotedQuestionIds = <String>{};
  SlidePosition? _reading;
  ViewerSnapshot? _previous;
  String? _loadedPrefix;
  final Set<int> _favorites = <int>{};
  final Map<int, String> _notes = <int, String>{};
  String? _dismissedSnippetId;
  final Set<String> _seenSnippetIds = <String>{};
  final Map<String, int> _votedOptions = <String, int>{};

  ViewerSnapshot? get snapshot => _repository.snapshot;
  ViewerSnapshot? get displayedSnapshot =>
      _reading == null || snapshot?.isWhiteboard == true
      ? snapshot
      : snapshot?.at(_reading!);
  bool get isReading => _reading != null && snapshot?.isWhiteboard != true;
  bool get showLaser =>
      snapshot?.isWhiteboard == true ||
      _reading == null ||
      _reading == snapshot?.position;
  bool get canNavigate =>
      connected &&
      snapshot?.status == 'presenting' &&
      snapshot?.isBlack == false &&
      snapshot?.isWhiteboard == false &&
      snapshot?.navigation != AudienceNavigation.live;
  bool get hasPrevious =>
      canNavigate && displayedSnapshot?.previousPosition != null;
  bool get hasNext => canNavigate && displayedSnapshot?.nextPosition != null;
  ValueListenable<LaserMark?> get laser => _repository.laser;
  ValueListenable<Map<String, List<SlideAnnotation>>> get annotations =>
      _repository.annotations;
  ClassroomSnapshot get classroom => _repository.classroom.value;
  List<SharedSnippet> get snippets => classroom.snippets;
  ActivityTimer? get timer => classroom.timer;
  QuickPoll? get poll => classroom.poll;
  List<AudienceQuestion> get questions => classroom.questions;
  bool get questionsEnabled => classroom.questionsEnabled;
  int get pendingQuestionCount => classroom.pendingQuestionCount;
  AudienceQuestion? get projectedQuestion => classroom.projectedQuestion;
  List<RaisedHand> get raisedHands => classroom.raisedHands;
  bool get handsEnabled => classroom.handsEnabled;
  String get studentName => _studentName;

  int get myHandQueuePosition {
    for (var i = 0; i < raisedHands.length; i++) {
      if (raisedHands[i].ownerTag == _studentTag) {
        return i + 1;
      }
    }
    return 0;
  }

  RaisedHand? get myRaisedHand =>
      raisedHands.where((hand) => hand.ownerTag == _studentTag).firstOrNull;

  bool get isMyHandRaised => myRaisedHand != null;

  bool get isMyHandCalled => myRaisedHand?.called ?? false;

  bool hasUpvotedQuestion(String questionId) =>
      _upvotedQuestionIds.contains(questionId);

  void setStudentName(String name) {
    final trimmed = name.trim();
    if (_studentName == trimmed) return;
    _studentName = trimmed;
    _voterStorage.saveStudentName(trimmed);
    notifyListeners();
  }

  void submitQuestion({
    required String text,
    bool anonymous = false,
    String? authorName,
  }) {
    final trimmed = text.trim();
    if (!connected || !questionsEnabled || trimmed.isEmpty) return;
    final effectiveName = anonymous
        ? ''
        : (authorName ?? _studentName).trim();
    if (!anonymous && authorName != null) {
      setStudentName(authorName);
    }
    final displayed = displayedSnapshot;
    final slideNumber =
        displayed != null && !displayed.isWhiteboard && !displayed.isBlack
        ? displayed.slideIndex + 1
        : null;
    _repository.submitQuestion(
      text: trimmed,
      authorName: effectiveName,
      studentId: _voterId,
      slideNumber: slideNumber,
    );
  }

  void toggleQuestionUpvote(String questionId) {
    if (!connected) return;
    final question = questions.where((q) => q.id == questionId).firstOrNull;
    if (question == null || question.answered) return;
    if (!_upvotedQuestionIds.remove(questionId)) {
      _upvotedQuestionIds.add(questionId);
    }
    _voterStorage.saveUpvotedQuestionIds(_upvotedQuestionIds);
    _repository.toggleQuestionUpvote(
      questionId: questionId,
      studentId: _voterId,
    );
    notifyListeners();
  }

  void raiseHand({String? name}) {
    if (!connected || !handsEnabled) return;
    final effectiveName = (name ?? _studentName).trim();
    if (name != null) {
      setStudentName(name);
    }
    _repository.setHandRaised(
      raised: true,
      name: effectiveName,
      studentId: _voterId,
    );
  }

  void lowerHand() {
    if (!connected) return;
    _repository.setHandRaised(
      raised: false,
      name: _studentName,
      studentId: _voterId,
    );
  }

  SharedSnippet? get activeSnippetNotification {
    final list = snippets;
    if (list.isEmpty) return null;
    final newest = list.first;
    if (_dismissedSnippetId == newest.id ||
        _seenSnippetIds.contains(newest.id)) {
      return null;
    }
    return newest;
  }

  int get unreadSnippetCount {
    var count = 0;
    for (final snippet in snippets) {
      if (!_seenSnippetIds.contains(snippet.id)) {
        count++;
      }
    }
    return count;
  }

  void dismissSnippetNotification() {
    final active = activeSnippetNotification;
    if (active == null) return;
    _dismissedSnippetId = active.id;
    _seenSnippetIds.add(active.id);
    notifyListeners();
  }

  void markAllSnippetsSeen() {
    var changed = false;
    for (final snippet in snippets) {
      if (_seenSnippetIds.add(snippet.id)) {
        changed = true;
      }
    }
    final newestId = snippets.isNotEmpty ? snippets.first.id : null;
    if (newestId != null && _dismissedSnippetId != newestId) {
      _dismissedSnippetId = newestId;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  int? votedOptionFor(String pollId) {
    final cached = _votedOptions[pollId];
    if (cached != null) return cached;
    final stored = _voterStorage.getVotedOption(pollId);
    if (stored != null) {
      _votedOptions[pollId] = stored;
    }
    return stored;
  }

  bool get hasVotedCurrentPoll {
    final current = poll;
    return current != null && votedOptionFor(current.id) != null;
  }

  void votePoll(int optionIndex) {
    final current = poll;
    if (current == null || !current.isOpen) return;
    if (optionIndex < 0 || optionIndex >= current.options.length) return;
    final previous = votedOptionFor(current.id);
    if (previous != null &&
        (!current.allowVoteChange || previous == optionIndex)) {
      return;
    }
    _votedOptions[current.id] = optionIndex;
    _voterStorage.saveVotedOption(current.id, optionIndex);
    _repository.votePoll(
      pollId: current.id,
      optionIndex: optionIndex,
      voterId: _voterId,
    );
    notifyListeners();
  }

  bool get connected => _repository.connected;
  Future<void> connect() => _repository.connect();

  Set<int> get favoriteSlides => Set<int>.unmodifiable(_favorites);
  bool isFavorite(int index) => _favorites.contains(index);

  String noteForSlide(int index) => _notes[index] ?? '';
  bool hasNote(int index) => noteForSlide(index).trim().isNotEmpty;
  bool get hasAnyNotes => _notes.values.any((note) => note.trim().isNotEmpty);

  void toggleFavorite(int index) {
    if (!_isValidSlideIndex(index)) return;
    if (!_favorites.remove(index)) {
      _favorites.add(index);
    }
    final prefix = _loadedPrefix;
    if (prefix != null) {
      final sorted = _favorites.toList()..sort();
      _platform.writeStorage('$prefix:favorites', jsonEncode(sorted));
    }
    notifyListeners();
  }

  void setNoteForSlide(int index, String text) {
    if (!_isValidSlideIndex(index)) return;
    if (text.isEmpty) {
      _notes.remove(index);
    } else {
      _notes[index] = text;
    }
    final prefix = _loadedPrefix;
    if (prefix != null) {
      _platform.writeStorage(
        '$prefix:notes',
        jsonEncode({
          for (final entry in _notes.entries)
            if (entry.value.isNotEmpty) '${entry.key}': entry.value,
        }),
      );
    }
    notifyListeners();
  }

  String buildNotesExport({required bool markdown}) {
    final current = snapshot;
    final rawTitle = current?.title.trim() ?? '';
    final title = rawTitle.isEmpty ? 'Apresentação' : rawTitle;
    final now = DateTime.now();
    final dateLabel =
        '${_pad2(now.day)}/${_pad2(now.month)}/${now.year} '
        '${_pad2(now.hour)}:${_pad2(now.minute)}';
    final indices = [
      for (final entry in _notes.entries)
        if (entry.value.trim().isNotEmpty) entry.key,
    ]..sort();

    final buffer = StringBuffer();
    if (markdown) {
      buffer.writeln('# Anotações — $title');
      buffer.writeln();
      buffer.writeln('Exportado em $dateLabel');
      if (indices.isEmpty) {
        buffer.writeln();
        buffer.writeln('_Nenhuma anotação registrada._');
      } else {
        for (final index in indices) {
          final slideTitle = current?.slideAt(index)?.title.trim() ?? '';
          final titleSuffix = slideTitle.isEmpty ? '' : ': $slideTitle';
          final starSuffix = isFavorite(index) ? ' ★' : '';
          buffer.writeln();
          buffer.writeln('## Slide ${index + 1}$titleSuffix$starSuffix');
          buffer.writeln();
          buffer.writeln(_notes[index]!.trim());
        }
      }
    } else {
      buffer.writeln('Anotações — $title');
      buffer.writeln('Exportado em $dateLabel');
      if (indices.isEmpty) {
        buffer.writeln();
        buffer.writeln('Nenhuma anotação registrada.');
      } else {
        for (final index in indices) {
          final slideTitle = current?.slideAt(index)?.title.trim() ?? '';
          final titleSuffix = slideTitle.isEmpty ? '' : ': $slideTitle';
          final starSuffix = isFavorite(index) ? ' ★' : '';
          buffer.writeln();
          buffer.writeln('Slide ${index + 1}$titleSuffix$starSuffix');
          buffer.writeln(_notes[index]!.trim());
        }
      }
    }
    return buffer.toString();
  }

  void exportNotes({required bool markdown}) {
    final content = buildNotesExport(markdown: markdown);
    final slug = _sanitizeSlug(snapshot?.title ?? '');
    final ext = markdown ? 'md' : 'txt';
    final mimeType = markdown
        ? 'text/markdown;charset=utf-8'
        : 'text/plain;charset=utf-8';
    _platform.downloadText(content, 'anotacoes-$slug.$ext', mimeType);
  }

  void downloadPngBytes(
    Uint8List bytes, {
    required int slideNumber,
    bool isWhiteboard = false,
  }) {
    final fileName = isWhiteboard
        ? 'quadro-anotacoes.png'
        : 'slide-${slideNumber.toString().padLeft(2, '0')}-anotacoes.png';
    _platform.downloadBytes(bytes, fileName, 'image/png');
  }

  void _classroomChanged() {
    if (snippets.isEmpty) {
      _seenSnippetIds.clear();
      _dismissedSnippetId = null;
    }
    notifyListeners();
  }

  void _changed() {
    final next = snapshot;
    final previous = _previous;
    _previous = next;
    final prefix = _storageKeyPrefix(next);
    if (prefix != _loadedPrefix) {
      _loadedPrefix = prefix;
      _loadLocalState(prefix, slideCount: next?.slides.length ?? 0);
    }
    final reading = _reading;
    if (reading != null &&
        (next == null ||
            next.status != 'presenting' ||
            next.navigation == AudienceNavigation.live ||
            next.instance != previous?.instance ||
            next.version != previous?.version ||
            next.lesson != previous?.lesson ||
            (!next.isBlack && next.frameAt(reading) == null))) {
      _reading = null;
    }
    notifyListeners();
  }

  bool _isValidSlideIndex(int index) {
    if (index < 0) return false;
    final slides = snapshot?.slides;
    if (slides != null && slides.isNotEmpty && index >= slides.length) {
      return false;
    }
    return true;
  }

  String? _storageKeyPrefix(ViewerSnapshot? current) {
    if (current == null || current.slides.isEmpty) return null;
    final slug = _sanitizeSlug(current.title);
    final hash = _stableHash(current.title);
    return 'apresentaqui:deck:$slug:$hash:${current.slides.length}';
  }

  void _loadLocalState(String? prefix, {required int slideCount}) {
    _favorites.clear();
    _notes.clear();
    if (prefix == null) return;

    final rawFavorites = _platform.readStorage('$prefix:favorites');
    if (rawFavorites != null && rawFavorites.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawFavorites);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is int && item >= 0 && item < slideCount) {
              _favorites.add(item);
            }
          }
        }
      } catch (_) {
        // Ignore malformed local storage data.
      }
    }

    final rawNotes = _platform.readStorage('$prefix:notes');
    if (rawNotes != null && rawNotes.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawNotes);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            final index = int.tryParse('${entry.key}');
            final value = entry.value;
            if (index != null &&
                index >= 0 &&
                index < slideCount &&
                value is String &&
                value.isNotEmpty) {
              _notes[index] = value;
            }
          }
        }
      } catch (_) {
        // Ignore malformed local storage data.
      }
    }
  }

  static String _pad2(int value) => value.toString().padLeft(2, '0');

  static int _stableHash(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }

  static String _sanitizeSlug(String raw) {
    const replacements = {
      'á': 'a',
      'à': 'a',
      'â': 'a',
      'ã': 'a',
      'ä': 'a',
      'é': 'e',
      'è': 'e',
      'ê': 'e',
      'ë': 'e',
      'í': 'i',
      'ì': 'i',
      'î': 'i',
      'ï': 'i',
      'ó': 'o',
      'ò': 'o',
      'ô': 'o',
      'õ': 'o',
      'ö': 'o',
      'ú': 'u',
      'ù': 'u',
      'û': 'u',
      'ü': 'u',
      'ç': 'c',
      'ñ': 'n',
    };
    final lower = raw.trim().toLowerCase();
    final buffer = StringBuffer();
    var lastWasDash = false;
    for (final rune in lower.runes) {
      final char = String.fromCharCode(rune);
      final normalized = replacements[char] ?? char;
      final code = normalized.codeUnitAt(0);
      final isAlphaNum =
          (code >= 97 && code <= 122) || (code >= 48 && code <= 57);
      if (isAlphaNum) {
        buffer.write(normalized);
        lastWasDash = false;
      } else if (!lastWasDash && buffer.isNotEmpty) {
        buffer.write('-');
        lastWasDash = true;
      }
    }
    var result = buffer.toString();
    while (result.endsWith('-')) {
      result = result.substring(0, result.length - 1);
    }
    return result.isEmpty ? 'apresentacao' : result;
  }

  void selectSlide(int index) {
    final slide = snapshot?.slideAt(index);
    if (slide != null) {
      _read((slideIndex: index, stepIndex: slide.firstStep));
    }
  }

  void previous() => _read(displayedSnapshot?.previousPosition);
  void next() => _read(displayedSnapshot?.nextPosition);

  void _read(SlidePosition? position) {
    if (!canNavigate || position == null) return;
    _reading = position;
    notifyListeners();
  }

  void followLive() {
    _reading = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _repository.removeListener(_changed);
    _repository.classroom.removeListener(_classroomChanged);
    super.dispose();
  }
}

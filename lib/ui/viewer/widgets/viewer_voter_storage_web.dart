import 'dart:convert';
import 'dart:math';

import 'package:web/web.dart' as web;

import 'viewer_voter_storage.dart';

const _voterIdKey = 'apresentaqui_voter_id';
const _pollKeyPrefix = 'apresentaqui_poll_';
const _studentNameKey = 'apresentaqui_student_name';
const _upvotedQuestionsKey = 'apresentaqui_upvoted_questions';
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

class BrowserViewerVoterStorage implements ViewerVoterStorage {
  String? _cachedVoterId;
  final Map<String, int> _memoryVotes = <String, int>{};
  String? _cachedName;
  Set<String>? _cachedUpvotes;

  @override
  String getOrCreateVoterId() {
    if (_cachedVoterId != null) return _cachedVoterId!;
    try {
      final existing = web.window.sessionStorage.getItem(_voterIdKey);
      if (existing != null && existing.isNotEmpty) {
        _cachedVoterId = existing;
        return existing;
      }
    } catch (_) {
      // Fall back to in-memory token if sessionStorage is restricted.
    }
    final token = _generateVoterToken();
    _cachedVoterId = token;
    try {
      web.window.sessionStorage.setItem(_voterIdKey, token);
    } catch (_) {
      // Ignore storage errors (e.g. private browsing SecurityError or quota).
    }
    return token;
  }

  @override
  int? getVotedOption(String pollId) {
    final cached = _memoryVotes[pollId];
    if (cached != null) return cached;
    try {
      final raw = web.window.sessionStorage.getItem('$_pollKeyPrefix$pollId');
      if (raw != null) {
        final parsed = int.tryParse(raw);
        if (parsed != null) {
          _memoryVotes[pollId] = parsed;
          return parsed;
        }
      }
    } catch (_) {
      // Ignore sessionStorage read failures.
    }
    return null;
  }

  @override
  void saveVotedOption(String pollId, int optionIndex) {
    _memoryVotes[pollId] = optionIndex;
    try {
      web.window.sessionStorage.setItem(
        '$_pollKeyPrefix$pollId',
        '$optionIndex',
      );
    } catch (_) {
      // Ignore sessionStorage write failures.
    }
  }

  @override
  String getStudentName() {
    if (_cachedName != null) return _cachedName!;
    try {
      final stored = web.window.localStorage.getItem(_studentNameKey);
      if (stored != null && stored.isNotEmpty) {
        _cachedName = stored;
        return stored;
      }
    } catch (_) {
      // Fall back to sessionStorage when localStorage is unavailable.
    }
    try {
      final raw = web.window.sessionStorage.getItem(_studentNameKey);
      if (raw != null) {
        _cachedName = raw;
        return raw;
      }
    } catch (_) {
      // Ignore storage read failures.
    }
    return _cachedName = '';
  }

  @override
  void saveStudentName(String name) {
    final trimmed = name.trim();
    _cachedName = trimmed;
    try {
      if (trimmed.isEmpty) {
        web.window.localStorage.removeItem(_studentNameKey);
      } else {
        web.window.localStorage.setItem(_studentNameKey, trimmed);
      }
    } catch (_) {
      // Fall back to sessionStorage when localStorage is unavailable.
    }
    try {
      if (trimmed.isEmpty) {
        web.window.sessionStorage.removeItem(_studentNameKey);
      } else {
        web.window.sessionStorage.setItem(_studentNameKey, trimmed);
      }
    } catch (_) {
      // Ignore storage write failures.
    }
  }

  @override
  Set<String> getUpvotedQuestionIds() {
    if (_cachedUpvotes != null) return Set<String>.from(_cachedUpvotes!);
    final parsed = <String>{};
    try {
      final raw = web.window.sessionStorage.getItem(_upvotedQuestionsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is String && item.isNotEmpty) parsed.add(item);
          }
        }
      }
    } catch (_) {
      // Ignore sessionStorage read failures.
    }
    _cachedUpvotes = parsed;
    return Set<String>.from(parsed);
  }

  @override
  void saveUpvotedQuestionIds(Set<String> ids) {
    _cachedUpvotes = Set<String>.from(ids);
    try {
      web.window.sessionStorage.setItem(
        _upvotedQuestionsKey,
        jsonEncode(_cachedUpvotes!.toList()),
      );
    } catch (_) {
      // Ignore sessionStorage write failures.
    }
  }
}

ViewerVoterStorage createViewerVoterStorage() => BrowserViewerVoterStorage();

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'presenter_support_directory.dart';

import '../../../domain/entities/recent_presentation.dart';

abstract interface class RecentPresentations {
  Future<List<RecentPresentation>> load();
  Future<void> save(List<RecentPresentation> entries);
  Future<String?> firstMissingPath(RecentPresentation entry);
  Future<bool> exists(RecentPresentation entry);

  static bool isTemporaryPath(String path) {
    final normalized = path.replaceAll('/', r'\').toLowerCase();
    return normalized.contains(r'local_presenter\deck_');
  }
}

class FileRecentPresentations implements RecentPresentations {
  FileRecentPresentations({this.directoryProvider});

  final Future<Directory> Function()? directoryProvider;

  Future<File> _file() async {
    final directory =
        await (directoryProvider ?? getPresenterSupportDirectory)();
    return File(p.join(directory.path, 'recent-presentations.json'));
  }

  @override
  Future<List<RecentPresentation>> load() async {
    final file = await _file();
    if (!await file.exists()) return const [];
    final List<RecentPresentation> entries = [];
    try {
      final data = jsonDecode(await file.readAsString());
      if (data is! List) return const [];
      for (final item in data) {
        if (item is! Map<String, dynamic>) continue;
        final title = item['title'];
        final paths = item['paths'];
        if (title is! String ||
            paths is! List ||
            paths.isEmpty ||
            !paths.every((path) => path is String && path.isNotEmpty)) {
          continue;
        }
        final stringPaths = paths.cast<String>();
        if (stringPaths.any(RecentPresentations.isTemporaryPath)) {
          continue;
        }
        entries.add(RecentPresentation(title: title, paths: stringPaths));
        if (entries.length == 10) break;
      }
    } on FormatException {
      return const [];
    }
    return List.unmodifiable(entries);
  }

  @override
  Future<void> save(List<RecentPresentation> entries) async {
    final validEntries = entries
        .where((entry) => !entry.paths.any(RecentPresentations.isTemporaryPath))
        .toList();
    final file = await _file();
    await file.parent.create(recursive: true);
    final temp = File(
      '${file.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await temp.writeAsString(
        jsonEncode([
          for (final entry in validEntries)
            {'title': entry.title, 'paths': entry.paths},
        ]),
        flush: true,
      );
      await temp.rename(file.path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }

  @override
  Future<String?> firstMissingPath(RecentPresentation entry) async {
    for (final path in entry.paths) {
      if (!await File(path).exists()) return path;
    }
    return null;
  }

  @override
  Future<bool> exists(RecentPresentation entry) async {
    if (entry.paths.isEmpty) return false;
    for (final path in entry.paths) {
      if (!await File(path).exists()) return false;
    }
    return true;
  }
}

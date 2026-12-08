import 'dart:io';

import 'package:path/path.dart' as p;

import 'presenter_support_directory.dart';

class AudienceDownloadPreference {
  AudienceDownloadPreference({this.directoryProvider});

  final Future<Directory> Function()? directoryProvider;

  Future<File> _file() async {
    final directory =
        await (directoryProvider ?? getPresenterSupportDirectory)();
    return File(p.join(directory.path, 'audience-download.txt'));
  }

  Future<bool> load() async {
    final file = await _file();
    if (!await file.exists()) return true;
    final value = (await file.readAsString()).trim().toLowerCase();
    if (value == 'false') return false;
    if (value == 'true') return true;
    return true;
  }

  Future<void> save(bool allow) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final temp = File(
      '${file.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await temp.writeAsString(allow ? 'true' : 'false', flush: true);
      await temp.rename(file.path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }
}

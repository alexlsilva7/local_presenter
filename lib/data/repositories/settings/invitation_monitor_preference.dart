import 'dart:io';

import 'package:path/path.dart' as p;

import 'presenter_support_directory.dart';

class InvitationMonitorPreference {
  InvitationMonitorPreference({this.directoryProvider});

  final Future<Directory> Function()? directoryProvider;

  Future<File> _file() async {
    final directory =
        await (directoryProvider ?? getPresenterSupportDirectory)();
    return File(p.join(directory.path, 'invitation-monitor.txt'));
  }

  Future<String?> load() async {
    final file = await _file();
    if (!await file.exists()) return null;
    final value = (await file.readAsString()).trim();
    return value.isEmpty ? null : value;
  }

  Future<void> save(String monitor) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.$pid.tmp');
    try {
      await temp.writeAsString(monitor, flush: true);
      await temp.rename(file.path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }
}

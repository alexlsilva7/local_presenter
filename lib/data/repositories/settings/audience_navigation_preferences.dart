import 'dart:io';

import 'package:path/path.dart' as p;

import 'presenter_support_directory.dart';

import '../../../domain/entities/audience_navigation.dart';

class AudienceNavigationPreferences {
  AudienceNavigationPreferences({this.directoryProvider});

  final Future<Directory> Function()? directoryProvider;

  Future<File> _file() async {
    final directory =
        await (directoryProvider ?? getPresenterSupportDirectory)();
    return File(p.join(directory.path, 'audience-navigation.txt'));
  }

  Future<AudienceNavigation> load() async {
    final file = await _file();
    if (!await file.exists()) return AudienceNavigation.live;
    final value = (await file.readAsString()).trim();
    return AudienceNavigation.values
            .where((mode) => mode.name == value)
            .firstOrNull ??
        AudienceNavigation.live;
  }

  Future<void> save(AudienceNavigation mode) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final temp = File(
      '${file.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await temp.writeAsString(mode.name, flush: true);
      await temp.rename(file.path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }
}

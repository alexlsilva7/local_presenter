import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'presenter_support_directory.dart';

import '../../../domain/entities/laser.dart';
import '../../../domain/entities/slide_annotation.dart';

abstract interface class LaserPreferences {
  Future<LaserSettings> load();
  Future<void> save(LaserSettings settings);
}

class FileLaserPreferences implements LaserPreferences {
  FileLaserPreferences({this.directoryProvider});

  final Future<Directory> Function()? directoryProvider;

  Future<File> _file() async {
    final directory =
        await (directoryProvider ?? getPresenterSupportDirectory)();
    return File(p.join(directory.path, 'laser-shortcut.json'));
  }

  @override
  Future<LaserSettings> load() async {
    final file = await _file();
    if (!await file.exists()) return const LaserSettings();
    try {
      final data = jsonDecode(await file.readAsString());
      if (data is Map) {
        final button = LaserMouseButton.values
            .where((choice) => choice.name == data['mouseButton'])
            .firstOrNull;
        final key = data['keyId'];
        return LaserSettings(
          shortcut: button != null
              ? LaserShortcut.mouse(button)
              : key is int && key > 0 && !AnnotationTool.usesKey(key)
              ? LaserShortcut.keyboard(key)
              : LaserShortcut.standard,
          appearance: laserAppearanceFromJson(data['appearance']),
        );
      }
    } on FormatException {
      // A partially written or edited preference can use the default.
    }
    return const LaserSettings();
  }

  @override
  Future<void> save(LaserSettings settings) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final temp = File(
      '${file.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await temp.writeAsString(
        jsonEncode({
          'keyId': settings.shortcut.keyId,
          'mouseButton': settings.shortcut.mouseButton?.name,
          'appearance': laserAppearanceToJson(settings.appearance),
        }),
        flush: true,
      );
      await temp.rename(file.path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }
}

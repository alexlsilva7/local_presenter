import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:local_presenter/data/repositories/settings/laser_preferences.dart';
import 'package:local_presenter/domain/entities/laser.dart';

void main() {
  test(
    'laser preferences migrate existing shortcuts and save appearance',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'laser-shortcut-test-',
      );
      addTearDown(() => directory.delete(recursive: true));
      FileLaserPreferences preferences() =>
          FileLaserPreferences(directoryProvider: () async => directory);

      final file = File('${directory.path}/laser-shortcut.json');
      expect(
        (await preferences().load()).shortcut.keyId,
        LaserShortcut.standard.keyId,
      );
      await file.writeAsString('{"keyId":107}');
      final legacy = await preferences().load();
      expect(legacy.shortcut.keyId, 0x6b);
      expect(legacy.appearance, defaultLaserAppearance);
      for (final key in [
        LogicalKeyboardKey.keyW,
        LogicalKeyboardKey.delete,
        LogicalKeyboardKey.backspace,
      ]) {
        await file.writeAsString('{"keyId":${key.keyId}}');
        expect(
          (await preferences().load()).shortcut.keyId,
          LaserShortcut.standard.keyId,
        );
      }
      const settings = LaserSettings(
        shortcut: LaserShortcut.mouse(LaserMouseButton.back),
        appearance: (
          shape: LaserShape.mouse,
          color: LaserColor.blue,
          size: LaserSize.large,
        ),
      );
      await preferences().save(settings);
      final reopened = await preferences().load();
      expect(reopened.shortcut.mouseButton, LaserMouseButton.back);
      expect(reopened.shortcut.keyId, isNull);
      expect(reopened.appearance, settings.appearance);

      await file.writeAsString('{');
      expect(
        (await preferences().load()).shortcut.keyId,
        LaserShortcut.standard.keyId,
      );
    },
  );
}

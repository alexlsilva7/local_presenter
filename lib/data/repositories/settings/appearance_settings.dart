import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../../domain/entities/appearance_theme.dart';
import 'presenter_support_directory.dart';

class AppearanceSettings extends ChangeNotifier
    implements ValueListenable<AppearanceTheme> {
  AppearanceSettings({this.directoryProvider});

  final Future<Directory> Function()? directoryProvider;
  final panelDark = ValueNotifier(false);
  AppearanceTheme _value = AppearanceTheme.standard;
  Future<void> _pending = Future.value();

  @override
  AppearanceTheme get value => _value;

  Future<File> _file() async {
    final directory =
        await (directoryProvider ?? getPresenterSupportDirectory)();
    return File(p.join(directory.path, 'appearance-theme.txt'));
  }

  Future<void> load() async {
    try {
      final file = await _file();
      if (await file.exists()) {
        _value = AppearanceTheme.fromId((await file.readAsString()).trim());
      }
      final panelFile = File(p.join(file.parent.path, 'presenter-dark.txt'));
      if (await panelFile.exists()) {
        panelDark.value = (await panelFile.readAsString()).trim() == 'true';
      }
    } on Exception catch (error) {
      debugPrint('Não foi possível ler o tema: $error');
    }
  }

  Future<void> selectPanelDark(bool dark) => _enqueue(() async {
    if (panelDark.value == dark) return;
    final file = await _file();
    await _write(File(p.join(file.parent.path, 'presenter-dark.txt')), '$dark');
    panelDark.value = dark;
  });

  @override
  void dispose() {
    panelDark.dispose();
    super.dispose();
  }

  Future<void> _write(File file, String contents) async {
    await file.parent.create(recursive: true);
    final temp = File(
      '${file.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await temp.writeAsString(contents, flush: true);
      await temp.rename(file.path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }

  Future<void> select(AppearanceTheme theme) => _enqueue(() async {
    if (theme == _value) return;
    await _write(await _file(), theme.name);
    _value = theme;
    notifyListeners();
  });

  Future<void> _enqueue(Future<void> Function() write) {
    final operation = _pending.then((_) => write());
    _pending = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }
}

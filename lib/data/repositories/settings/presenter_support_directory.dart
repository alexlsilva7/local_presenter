import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

Future<Directory> getPresenterSupportDirectory() async {
  final directory = await getApplicationSupportDirectory();
  // Windows path_provider uses ProductName in the path. Keep the on-disk
  // preference location stable across the change to the display name.
  if (Platform.isWindows && p.basename(directory.path) == 'Apresentaqui') {
    return Directory(p.join(directory.parent.path, 'Local Presenter'));
  }
  return directory;
}

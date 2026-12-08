import 'dart:convert';
import 'dart:typed_data';

import 'viewer_web_platform.dart';

class InMemoryViewerWebPlatform implements ViewerWebPlatform {
  final Map<String, String> storage = {};
  final List<({String fileName, String mimeType, Uint8List bytes})> downloads =
      [];

  @override
  String? readStorage(String key) => storage[key];

  @override
  void writeStorage(String key, String value) {
    storage[key] = value;
  }

  @override
  void removeStorage(String key) {
    storage.remove(key);
  }

  @override
  void downloadBytes(Uint8List bytes, String fileName, String mimeType) {
    downloads.add((
      fileName: fileName,
      mimeType: mimeType,
      bytes: Uint8List.fromList(bytes),
    ));
  }

  @override
  void downloadText(String content, String fileName, String mimeType) {
    downloadBytes(utf8.encode(content), fileName, mimeType);
  }
}

ViewerWebPlatform createViewerWebPlatform() => InMemoryViewerWebPlatform();

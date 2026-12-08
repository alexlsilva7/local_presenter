import 'dart:typed_data';

import 'viewer_web_platform_stub.dart'
    if (dart.library.js_interop) 'viewer_web_platform_web.dart'
    as impl;

/// Platform bridge for browser persistence and file downloads in the viewer.
abstract class ViewerWebPlatform {
  String? readStorage(String key);

  void writeStorage(String key, String value);

  void removeStorage(String key);

  void downloadBytes(Uint8List bytes, String fileName, String mimeType);

  void downloadText(String content, String fileName, String mimeType);
}

ViewerWebPlatform createViewerWebPlatform() => impl.createViewerWebPlatform();

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'viewer_web_platform.dart';

class BrowserViewerWebPlatform implements ViewerWebPlatform {
  @override
  String? readStorage(String key) {
    try {
      return web.window.localStorage.getItem(key);
    } catch (_) {
      return null;
    }
  }

  @override
  void writeStorage(String key, String value) {
    try {
      web.window.localStorage.setItem(key, value);
    } catch (_) {
      // Ignore storage errors (e.g. private browsing SecurityError or quota).
    }
  }

  @override
  void removeStorage(String key) {
    try {
      web.window.localStorage.removeItem(key);
    } catch (_) {
      // Ignore storage errors in restricted browser contexts.
    }
  }

  @override
  void downloadBytes(Uint8List bytes, String fileName, String mimeType) {
    final blob = web.Blob(
      <web.BlobPart>[bytes.toJS].toJS,
      web.BlobPropertyBag(type: mimeType),
    );
    final url = web.URL.createObjectURL(blob);
    final anchor = web.HTMLAnchorElement()
      ..href = url
      ..download = fileName
      ..style.display = 'none';
    final body = web.document.body;
    if (body != null) {
      body.appendChild(anchor);
      anchor.click();
      anchor.remove();
    } else {
      anchor.click();
    }
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 200), () {
        try {
          web.URL.revokeObjectURL(url);
        } catch (_) {
          // Ignore errors if the browser already released the object URL.
        }
      }),
    );
  }

  @override
  void downloadText(String content, String fileName, String mimeType) {
    downloadBytes(utf8.encode(content), fileName, mimeType);
  }
}

ViewerWebPlatform createViewerWebPlatform() => BrowserViewerWebPlatform();

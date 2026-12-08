import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

abstract interface class ClipboardImageService {
  Future<Uint8List?> readImageBytes();
}

class Win32ClipboardImageService implements ClipboardImageService {
  const Win32ClipboardImageService();

  static const int _cfDib = 8;
  static const int _cfDibV5 = 17;
  static const int _biBitfields = 3;
  static const int _openAttempts = 5;
  static const Duration _openRetryDelay = Duration(milliseconds: 20);

  static _Win32ClipboardBindings? _bindings;

  static _Win32ClipboardBindings get _win32 =>
      _bindings ??= _Win32ClipboardBindings();

  @override
  Future<Uint8List?> readImageBytes() async {
    if (!Platform.isWindows) return null;
    try {
      final win32 = _win32;
      var opened = false;
      for (var attempt = 0; attempt < _openAttempts; attempt++) {
        if (win32.openClipboard(0) != 0) {
          opened = true;
          break;
        }
        if (attempt + 1 < _openAttempts) {
          await Future<void>.delayed(_openRetryDelay);
        }
      }
      if (!opened) return null;

      try {
        final pngFormat = win32.pngFormat;
        if (pngFormat != 0) {
          final pngBytes = _readFormatBytes(win32, pngFormat);
          if (pngBytes != null && pngBytes.isNotEmpty) {
            return pngBytes;
          }
        }

        final dibBytes = _readFormatBytes(win32, _cfDib);
        if (dibBytes != null) {
          final bmp = wrapDibAsBmp(dibBytes);
          if (bmp != null) return bmp;
        }

        final dibV5Bytes = _readFormatBytes(win32, _cfDibV5);
        if (dibV5Bytes != null) {
          final bmp = wrapDibAsBmp(dibV5Bytes);
          if (bmp != null) return bmp;
        }

        return null;
      } finally {
        win32.closeClipboard();
      }
    } catch (_) {
      return null;
    }
  }

  static Uint8List? _readFormatBytes(
    _Win32ClipboardBindings win32,
    int format,
  ) {
    if (win32.isClipboardFormatAvailable(format) == 0) return null;
    final handle = win32.getClipboardData(format);
    if (handle.address == 0) return null;
    final size = win32.globalSize(handle);
    if (size <= 0) return null;
    final pointer = win32.globalLock(handle);
    if (pointer.address == 0) return null;
    try {
      return Uint8List.fromList(pointer.cast<Uint8>().asTypedList(size));
    } finally {
      win32.globalUnlock(handle);
    }
  }

  /// Wraps raw Win32 CF_DIB / CF_DIBV5 bytes with a 14-byte BITMAPFILEHEADER.
  static Uint8List? wrapDibAsBmp(Uint8List dibBytes) {
    if (dibBytes.length < 40) return null;
    final header = ByteData.sublistView(dibBytes);
    final biSize = header.getUint32(0, Endian.little);
    if (biSize < 40 || biSize > dibBytes.length) return null;

    final biBitCount = header.getUint16(14, Endian.little);
    final biCompression = header.getUint32(16, Endian.little);
    final biClrUsed = header.getUint32(32, Endian.little);

    final int colorTableSize;
    if (biSize == 40) {
      if (biCompression == _biBitfields &&
          (biBitCount == 16 || biBitCount == 32)) {
        colorTableSize = 12;
      } else if (biClrUsed > 0) {
        colorTableSize = biClrUsed * 4;
      } else if (biBitCount > 0 && biBitCount <= 8) {
        colorTableSize = (1 << biBitCount) * 4;
      } else {
        colorTableSize = 0;
      }
    } else if (biSize >= 52) {
      if (biClrUsed > 0) {
        colorTableSize = biClrUsed * 4;
      } else if (biBitCount > 0 && biBitCount <= 8) {
        colorTableSize = (1 << biBitCount) * 4;
      } else {
        colorTableSize = 0;
      }
    } else {
      colorTableSize = biClrUsed > 0
          ? biClrUsed * 4
          : (biBitCount > 0 && biBitCount <= 8 ? (1 << biBitCount) * 4 : 0);
    }

    const fileHeaderSize = 14;
    final bfSize = fileHeaderSize + dibBytes.length;
    final bfOffBits = fileHeaderSize + biSize + colorTableSize;
    if (bfOffBits > bfSize) return null;

    final bmp = Uint8List(bfSize);
    bmp[0] = 0x42; // 'B'
    bmp[1] = 0x4D; // 'M'
    final bmpHeader = ByteData.sublistView(bmp, 0, fileHeaderSize);
    bmpHeader.setUint32(2, bfSize, Endian.little);
    bmpHeader.setUint32(6, 0, Endian.little);
    bmpHeader.setUint32(10, bfOffBits, Endian.little);
    bmp.setRange(fileHeaderSize, bfSize, dibBytes);
    return bmp;
  }
}

class _Win32ClipboardBindings {
  _Win32ClipboardBindings()
    : _user32 = DynamicLibrary.open('user32.dll'),
      _kernel32 = DynamicLibrary.open('kernel32.dll') {
    openClipboard = _user32
        .lookupFunction<Int32 Function(IntPtr), int Function(int)>(
          'OpenClipboard',
        );
    closeClipboard = _user32.lookupFunction<Int32 Function(), int Function()>(
      'CloseClipboard',
    );
    isClipboardFormatAvailable = _user32
        .lookupFunction<Int32 Function(Uint32), int Function(int)>(
          'IsClipboardFormatAvailable',
        );
    registerClipboardFormatW = _user32
        .lookupFunction<
          Uint32 Function(Pointer<Uint16>),
          int Function(Pointer<Uint16>)
        >('RegisterClipboardFormatW');
    getClipboardData = _user32
        .lookupFunction<
          Pointer<Void> Function(Uint32),
          Pointer<Void> Function(int)
        >('GetClipboardData');

    globalLock = _kernel32
        .lookupFunction<
          Pointer<Void> Function(Pointer<Void>),
          Pointer<Void> Function(Pointer<Void>)
        >('GlobalLock');
    globalUnlock = _kernel32
        .lookupFunction<
          Int32 Function(Pointer<Void>),
          int Function(Pointer<Void>)
        >('GlobalUnlock');
    globalSize = _kernel32
        .lookupFunction<
          Size Function(Pointer<Void>),
          int Function(Pointer<Void>)
        >('GlobalSize');
    globalAlloc = _kernel32
        .lookupFunction<
          Pointer<Void> Function(Uint32, Size),
          Pointer<Void> Function(int, int)
        >('GlobalAlloc');
    globalFree = _kernel32
        .lookupFunction<
          Pointer<Void> Function(Pointer<Void>),
          Pointer<Void> Function(Pointer<Void>)
        >('GlobalFree');

    pngFormat = _registerFormat('PNG');
  }

  static const int _gptr = 0x0040;

  final DynamicLibrary _user32;
  final DynamicLibrary _kernel32;

  late final int Function(int) openClipboard;
  late final int Function() closeClipboard;
  late final int Function(int) isClipboardFormatAvailable;
  late final int Function(Pointer<Uint16>) registerClipboardFormatW;
  late final Pointer<Void> Function(int) getClipboardData;

  late final Pointer<Void> Function(Pointer<Void>) globalLock;
  late final int Function(Pointer<Void>) globalUnlock;
  late final int Function(Pointer<Void>) globalSize;
  late final Pointer<Void> Function(int, int) globalAlloc;
  late final Pointer<Void> Function(Pointer<Void>) globalFree;

  late final int pngFormat;

  int _registerFormat(String name) {
    final units = name.codeUnits;
    final byteCount = (units.length + 1) * 2;
    final raw = globalAlloc(_gptr, byteCount);
    if (raw.address == 0) return 0;
    try {
      final utf16 = raw.cast<Uint16>();
      for (var i = 0; i < units.length; i++) {
        utf16[i] = units[i];
      }
      utf16[units.length] = 0;
      return registerClipboardFormatW(utf16);
    } finally {
      globalFree(raw);
    }
  }
}

import 'dart:ffi';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

enum PresenterSoundKind { handRaised, question, timerFinished }

typedef _GetProcessHeapNative = Pointer<Void> Function();
typedef _GetProcessHeapDart = Pointer<Void> Function();

typedef _HeapAllocNative =
    Pointer<Uint8> Function(Pointer<Void> hHeap, Uint32 dwFlags, IntPtr dwBytes);
typedef _HeapAllocDart =
    Pointer<Uint8> Function(Pointer<Void> hHeap, int dwFlags, int dwBytes);

typedef _PlaySoundWNative =
    Int32 Function(Pointer<Uint8> pszSound, Pointer<Void> hmod, Uint32 fdwSound);
typedef _PlaySoundWDart =
    int Function(Pointer<Uint8> pszSound, Pointer<Void> hmod, int fdwSound);

const int _sndAsync = 0x0001;
const int _sndNoDefault = 0x0002;
const int _sndMemory = 0x0004;

/// Generates a gentle, low-volume 16-bit PCM WAV chime in memory.
Uint8List buildSoftChimeWav(PresenterSoundKind kind) {
  const sampleRate = 44100;
  final notes = switch (kind) {
    // Single soft warm marimba/bell tone (E5)
    PresenterSoundKind.handRaised => const [
      (freq: 659.25, startSec: 0.0, durSec: 0.30, amp: 0.13),
    ],
    // Soft 2-note rising bubble chime (C5 -> G5)
    PresenterSoundKind.question => const [
      (freq: 523.25, startSec: 0.0, durSec: 0.22, amp: 0.11),
      (freq: 659.25, startSec: 0.11, durSec: 0.30, amp: 0.12),
    ],
    // Gentle 3-note triad chime for timer completion (C5 -> E5 -> G5)
    PresenterSoundKind.timerFinished => const [
      (freq: 523.25, startSec: 0.0, durSec: 0.22, amp: 0.13),
      (freq: 659.25, startSec: 0.13, durSec: 0.24, amp: 0.13),
      (freq: 783.99, startSec: 0.26, durSec: 0.38, amp: 0.14),
    ],
  };

  var totalSec = 0.0;
  for (final n in notes) {
    final end = n.startSec + n.durSec;
    if (end > totalSec) totalSec = end;
  }
  final numSamples = (totalSec * sampleRate).ceil();
  final dataSize = numSamples * 2;
  final bytes = ByteData(44 + dataSize);

  // RIFF/WAVE header
  void writeAscii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      bytes.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  writeAscii(0, 'RIFF');
  bytes.setUint32(4, 36 + dataSize, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  bytes.setUint32(16, 16, Endian.little); // PCM chunk size
  bytes.setUint16(20, 1, Endian.little); // PCM format
  bytes.setUint16(22, 1, Endian.little); // Mono
  bytes.setUint32(24, sampleRate, Endian.little);
  bytes.setUint32(28, sampleRate * 2, Endian.little); // Byte rate
  bytes.setUint16(32, 2, Endian.little); // Block align
  bytes.setUint16(34, 16, Endian.little); // Bits per sample
  writeAscii(36, 'data');
  bytes.setUint32(40, dataSize, Endian.little);

  const attackSec = 0.018;
  for (var i = 0; i < numSamples; i++) {
    final t = i / sampleRate;
    var sample = 0.0;
    for (final n in notes) {
      final local = t - n.startSec;
      if (local < 0 || local > n.durSec) continue;
      // Smooth raised-cosine fade-in + exponential decay (zero click)
      final attack = local < attackSec
          ? 0.5 * (1 - cos(pi * local / attackSec))
          : 1.0;
      final progress = local / n.durSec;
      final decay = exp(-4.8 * progress) * (1 - progress);
      final env = attack * decay;
      final phase = 2 * pi * n.freq * local;
      // Warm fundamental + very subtle 2nd harmonic
      sample += n.amp * env * (0.88 * sin(phase) + 0.12 * sin(2 * phase));
    }
    final pcm = (sample.clamp(-0.95, 0.95) * 32767).round();
    bytes.setInt16(44 + i * 2, pcm, Endian.little);
  }

  return bytes.buffer.asUint8List();
}

class _WindowsSoftSoundPlayer {
  _WindowsSoftSoundPlayer._();

  static final _WindowsSoftSoundPlayer instance = _WindowsSoftSoundPlayer._();

  bool _initialized = false;
  bool _available = false;
  late _GetProcessHeapDart _getProcessHeap;
  late _HeapAllocDart _heapAlloc;
  late _PlaySoundWDart _playSoundW;
  final Map<PresenterSoundKind, Pointer<Uint8>> _nativeBuffers = {};

  void _ensureInit() {
    if (_initialized) return;
    _initialized = true;
    try {
      final kernel32 = DynamicLibrary.open('kernel32.dll');
      final winmm = DynamicLibrary.open('winmm.dll');
      _getProcessHeap = kernel32
          .lookupFunction<_GetProcessHeapNative, _GetProcessHeapDart>(
            'GetProcessHeap',
          );
      _heapAlloc = kernel32.lookupFunction<_HeapAllocNative, _HeapAllocDart>(
        'HeapAlloc',
      );
      _playSoundW = winmm.lookupFunction<_PlaySoundWNative, _PlaySoundWDart>(
        'PlaySoundW',
      );
      _available = true;
    } catch (error) {
      debugPrint('Soft sound player unavailable: $error');
      _available = false;
    }
  }

  void play(PresenterSoundKind kind) {
    if (!Platform.isWindows || Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }
    _ensureInit();
    if (!_available) return;
    try {
      final buffer = _nativeBuffers.putIfAbsent(kind, () {
        final wav = buildSoftChimeWav(kind);
        final heap = _getProcessHeap();
        final ptr = _heapAlloc(heap, 0, wav.length);
        if (ptr == nullptr) return nullptr;
        ptr.asTypedList(wav.length).setAll(0, wav);
        return ptr;
      });
      if (buffer == nullptr) return;
      _playSoundW(buffer, nullptr, _sndMemory | _sndAsync | _sndNoDefault);
    } catch (error) {
      debugPrint('Failed to play soft chime: $error');
    }
  }
}

/// Plays a soft, non-intrusive chime on Windows desktop for presenter notifications.
void playPresenterSoftChime(PresenterSoundKind kind) {
  _WindowsSoftSoundPlayer.instance.play(kind);
}

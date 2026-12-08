import 'dart:async';

import 'package:web/web.dart' as web;

/// Plays a gentle, discrete 2-note sine chime (C5 -> E5) using Web Audio API.
/// Swallows all errors so browser autoplay restrictions never throw.
void playTimerFinishedChime() {
  try {
    final ctx = web.AudioContext();
    if (ctx.state == 'suspended') {
      ctx.resume();
    }
    final now = ctx.currentTime;
    _scheduleNote(ctx, frequency: 523.25, start: now, end: now + 0.22);
    _scheduleNote(ctx, frequency: 659.25, start: now + 0.16, end: now + 0.45);
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 650), () {
        try {
          ctx.close();
        } catch (_) {
          // Ignore errors if the browser already closed the audio context.
        }
      }),
    );
  } catch (_) {
    // Ignore Web Audio / autoplay errors gracefully.
  }
}

void _scheduleNote(
  web.AudioContext ctx, {
  required double frequency,
  required double start,
  required double end,
}) {
  final osc = ctx.createOscillator();
  final gain = ctx.createGain();
  osc.type = 'sine';
  osc.frequency.setValueAtTime(frequency, start);

  gain.gain.setValueAtTime(0.0001, start);
  gain.gain.linearRampToValueAtTime(0.12, start + 0.02);
  gain.gain.exponentialRampToValueAtTime(0.0001, end);

  osc.connect(gain);
  gain.connect(ctx.destination);

  osc.start(start);
  osc.stop(end + 0.02);
}

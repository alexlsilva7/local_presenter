import 'viewer_classroom_sound_stub.dart'
    if (dart.library.js_interop) 'viewer_classroom_sound_web.dart'
    as impl;

/// Plays a subtle two-note chime when an activity timer finishes.
void playTimerFinishedChime() => impl.playTimerFinishedChime();

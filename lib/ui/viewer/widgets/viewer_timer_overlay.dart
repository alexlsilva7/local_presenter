import 'dart:async';

import 'package:flutter/material.dart';

import '../../../domain/entities/classroom_tools.dart';

/// Displays the synchronized classroom activity timer in fullscreen or corner
/// mode, ticking locally every 250ms while running.
class ViewerTimerOverlay extends StatefulWidget {
  const ViewerTimerOverlay({super.key, required this.timer, this.onFinished});

  final ActivityTimer timer;
  final VoidCallback? onFinished;

  @override
  State<ViewerTimerOverlay> createState() => _ViewerTimerOverlayState();
}

class _ViewerTimerOverlayState extends State<ViewerTimerOverlay> {
  Timer? _ticker;
  String? _chimePlayedForId;
  bool _minimized = false;
  bool _wasRunning = false;

  @override
  void initState() {
    super.initState();
    _wasRunning =
        widget.timer.status == TimerStatus.running && !widget.timer.isExpired;
    _syncTicker();
  }

  @override
  void didUpdateWidget(ViewerTimerOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.timer;
    final prev = oldWidget.timer;

    if (next.id != prev.id) {
      _minimized = false;
      _wasRunning = next.status == TimerStatus.running && !next.isExpired;
    } else if (next.status == TimerStatus.running && !next.isExpired) {
      _wasRunning = true;
    } else if (next.status == TimerStatus.finished && _wasRunning) {
      _wasRunning = false;
      _triggerChimeIfNeeded(next);
    }

    _syncTicker();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _syncTicker() {
    final timer = widget.timer;
    if (timer.status == TimerStatus.running && !timer.isExpired) {
      _ticker ??= Timer.periodic(
        const Duration(milliseconds: 250),
        (_) => _onTick(),
      );
    } else {
      _ticker?.cancel();
      _ticker = null;
      if (timer.status == TimerStatus.running && timer.isExpired) {
        _wasRunning = false;
        _triggerChimeIfNeeded(timer);
      }
    }
  }

  void _onTick() {
    if (!mounted) return;
    final timer = widget.timer;
    if (timer.status != TimerStatus.running) {
      _ticker?.cancel();
      _ticker = null;
      return;
    }
    if (timer.currentRemainingMs <= 0) {
      _ticker?.cancel();
      _ticker = null;
      _wasRunning = false;
      _triggerChimeIfNeeded(timer);
    }
    setState(() {});
  }

  void _triggerChimeIfNeeded(ActivityTimer timer) {
    if (!timer.soundEnabled) return;
    if (_chimePlayedForId == timer.id) return;
    _chimePlayedForId = timer.id;
    widget.onFinished?.call();
  }

  @override
  Widget build(BuildContext context) {
    final timer = widget.timer;
    final showFullscreen =
        timer.displayMode == TimerDisplayMode.fullscreen && !_minimized;

    if (showFullscreen) {
      return _buildFullscreen(context, timer);
    }
    return _buildCornerPill(context, timer);
  }

  Widget _buildFullscreen(BuildContext context, ActivityTimer timer) {
    final scheme = Theme.of(context).colorScheme;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final remainingText = timer.formattedRemaining(nowMs);
    final progress = timer.progressAt(nowMs);
    final expired =
        timer.status == TimerStatus.finished ||
        timer.remainingMillisecondsAt(nowMs) <= 0;
    final paused = !expired && timer.status == TimerStatus.paused;
    final statusLabel = expired
        ? 'Tempo esgotado!'
        : paused
        ? 'Pausado'
        : 'Tempo restante';

    return ColoredBox(
      color: Colors.black.withValues(alpha: 0.78),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 380;
              return ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Material(
                  color: scheme.surfaceContainerHigh,
                  elevation: 12,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                    side: BorderSide(
                      color: expired
                          ? scheme.error.withValues(alpha: 0.7)
                          : scheme.outlineVariant,
                    ),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: narrow ? 20 : 28,
                      vertical: narrow ? 22 : 28,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              expired
                                  ? Icons.alarm_on_rounded
                                  : paused
                                  ? Icons.pause_circle_outline_rounded
                                  : Icons.timer_outlined,
                              size: 20,
                              color: expired ? scheme.error : scheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                statusLabel,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: expired
                                      ? scheme.error
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (timer.title.trim().isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            timer.title.trim(),
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: narrow ? 17 : 20,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            remainingText,
                            style: TextStyle(
                              fontSize: narrow ? 56 : 72,
                              fontWeight: FontWeight.w700,
                              height: 1.05,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              color: expired ? scheme.error : scheme.onSurface,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 8,
                            color: expired ? scheme.error : scheme.primary,
                            backgroundColor: scheme.surfaceContainerHighest,
                          ),
                        ),
                        const SizedBox(height: 20),
                        OutlinedButton.icon(
                          onPressed: () => setState(() => _minimized = true),
                          icon: const Icon(
                            Icons.close_fullscreen_rounded,
                            size: 18,
                          ),
                          label: const Text('Minimizar'),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildCornerPill(BuildContext context, ActivityTimer timer) {
    final scheme = Theme.of(context).colorScheme;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final remainingText = timer.formattedRemaining(nowMs);
    final progress = timer.progressAt(nowMs);
    final expired =
        timer.status == TimerStatus.finished ||
        timer.remainingMillisecondsAt(nowMs) <= 0;
    final paused = !expired && timer.status == TimerStatus.paused;
    final canExpand =
        timer.displayMode == TimerDisplayMode.fullscreen && _minimized;
    final hasTitle = timer.title.trim().isNotEmpty;

    return Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 220),
          child: Material(
            color: scheme.surfaceContainerHigh.withValues(alpha: 0.94),
            elevation: 6,
            shadowColor: Colors.black.withValues(alpha: 0.3),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: expired
                    ? scheme.error.withValues(alpha: 0.7)
                    : scheme.outlineVariant,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: canExpand
                  ? () => setState(() => _minimized = false)
                  : null,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          expired
                              ? Icons.alarm_on_rounded
                              : paused
                              ? Icons.pause_rounded
                              : Icons.timer_outlined,
                          size: 17,
                          color: expired ? scheme.error : scheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          remainingText,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: expired ? scheme.error : scheme.onSurface,
                          ),
                        ),
                        if (canExpand) ...[
                          const SizedBox(width: 6),
                          Icon(
                            Icons.open_in_full_rounded,
                            size: 14,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ],
                    ),
                    if (hasTitle) ...[
                      const SizedBox(height: 2),
                      Text(
                        timer.title.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 4,
                        color: expired ? scheme.error : scheme.primary,
                        backgroundColor: scheme.surfaceContainerHighest,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

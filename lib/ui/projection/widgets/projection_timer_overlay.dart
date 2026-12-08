import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../../../domain/entities/appearance_theme.dart';
import '../../../domain/entities/classroom_tools.dart';

class ProjectionTimerOverlay extends StatefulWidget {
  const ProjectionTimerOverlay({
    super.key,
    required this.timer,
    this.appearance,
  });

  final ActivityTimer timer;
  final AppearanceTheme? appearance;

  @override
  State<ProjectionTimerOverlay> createState() => _ProjectionTimerOverlayState();
}

class _ProjectionTimerOverlayState extends State<ProjectionTimerOverlay> {
  Timer? _ticker;

  bool get _shouldTick =>
      widget.timer.status == TimerStatus.running && !widget.timer.isExpired;

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant ProjectionTimerOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTicker();
  }

  void _syncTicker() {
    if (_shouldTick) {
      _ticker ??= Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (!mounted) return;
        if (!_shouldTick) {
          _ticker?.cancel();
          _ticker = null;
        }
        setState(() {});
      });
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _ticker = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.appearance != null
        ? AppPalette.forTheme(widget.appearance!)
        : AppPalette.of(context);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final timer = widget.timer;
    final remainingMs = timer.remainingMillisecondsAt(nowMs);
    final isExpired = timer.status == TimerStatus.finished || remainingMs <= 0;
    final isPaused = !isExpired && timer.status == TimerStatus.paused;
    final formatted = timer.formattedRemaining(nowMs);
    final progress = timer.progressAt(nowMs);
    final customTitle = timer.title.trim();
    final displayTitle = customTitle.isNotEmpty ? customTitle : 'Temporizador';
    final statusLabel = isExpired
        ? 'Tempo encerrado'
        : isPaused
        ? 'Pausado'
        : null;

    final semanticLabel = isExpired
        ? 'Temporizador $displayTitle: tempo encerrado'
        : isPaused
        ? 'Temporizador $displayTitle: pausado em $formatted'
        : 'Temporizador $displayTitle: $formatted restantes';

    return Semantics(
      container: true,
      label: semanticLabel,
      child: timer.displayMode == TimerDisplayMode.fullscreen
          ? _FullscreenTimer(
              palette: palette,
              title: displayTitle,
              formatted: formatted,
              progress: progress,
              statusLabel: statusLabel,
              isExpired: isExpired,
              isPaused: isPaused,
            )
          : _CornerTimer(
              palette: palette,
              title: customTitle,
              formatted: formatted,
              progress: progress,
              statusLabel: statusLabel,
              isExpired: isExpired,
              isPaused: isPaused,
            ),
    );
  }
}

class _FullscreenTimer extends StatelessWidget {
  const _FullscreenTimer({
    required this.palette,
    required this.title,
    required this.formatted,
    required this.progress,
    required this.statusLabel,
    required this.isExpired,
    required this.isPaused,
  });

  final AppPalette palette;
  final String title;
  final String formatted;
  final double progress;
  final String? statusLabel;
  final bool isExpired;
  final bool isPaused;

  @override
  Widget build(BuildContext context) {
    final accentColor = isExpired ? AppColors.warningDark : palette.accent;

    return ColoredBox(
      color: palette.dark.withValues(alpha: 0.96),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, bounds) {
            final shortest = bounds.biggest.shortestSide;
            final scale = (shortest / 720).clamp(0.55, 1.8);
            final clockSize = (148 * scale).clamp(64.0, 240.0);
            final titleSize = (36 * scale).clamp(20.0, 56.0);
            final maxContentWidth = (bounds.maxWidth * 0.78).clamp(
              260.0,
              920.0,
            );
            final barHeight = (12 * scale).clamp(8.0, 18.0);

            return Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.all((32 * scale).clamp(16.0, 56.0)),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxContentWidth),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isExpired
                                ? Icons.timer_off_outlined
                                : Icons.timer_outlined,
                            color: accentColor,
                            size: (titleSize * 0.95).clamp(22.0, 48.0),
                          ),
                          SizedBox(width: (14 * scale).clamp(8.0, 20.0)),
                          Flexible(
                            child: Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: titleSize,
                                fontWeight: FontWeight.w600,
                                color: Colors.white.withValues(alpha: 0.92),
                                height: 1.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: (24 * scale).clamp(12.0, 40.0)),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          formatted,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: clockSize,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -2,
                            height: 1.05,
                            color: isExpired ? AppColors.warningDark : Colors.white,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      SizedBox(height: (28 * scale).clamp(14.0, 44.0)),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(barHeight),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: barHeight,
                          backgroundColor: palette.darkBorder.withValues(
                            alpha: 0.65,
                          ),
                          valueColor: AlwaysStoppedAnimation<Color>(accentColor),
                        ),
                      ),
                      if (statusLabel != null) ...[
                        SizedBox(height: (24 * scale).clamp(12.0, 36.0)),
                        _StatusPill(
                          label: statusLabel!,
                          palette: palette,
                          isExpired: isExpired,
                          isPaused: isPaused,
                          fontSize: (20 * scale).clamp(14.0, 28.0),
                          horizontalPadding: (20 * scale).clamp(14.0, 28.0),
                          verticalPadding: (10 * scale).clamp(6.0, 14.0),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _CornerTimer extends StatelessWidget {
  const _CornerTimer({
    required this.palette,
    required this.title,
    required this.formatted,
    required this.progress,
    required this.statusLabel,
    required this.isExpired,
    required this.isPaused,
  });

  final AppPalette palette;
  final String title;
  final String formatted;
  final double progress;
  final String? statusLabel;
  final bool isExpired;
  final bool isPaused;

  @override
  Widget build(BuildContext context) {
    final accentColor = isExpired ? AppColors.warningDark : palette.accent;
    final borderColor = isExpired
        ? AppColors.warningDark.withValues(alpha: 0.8)
        : palette.darkBorder;

    return LayoutBuilder(
      builder: (context, bounds) {
        final scale = (bounds.biggest.shortestSide / 720).clamp(0.85, 1.5);
        final margin = (20 * scale).clamp(12.0, 32.0);
        final minWidth = (180 * scale).clamp(160.0, 260.0);
        final maxWidth = (280 * scale).clamp(220.0, 380.0);
        final clockSize = (36 * scale).clamp(28.0, 52.0);

        return SafeArea(
          minimum: EdgeInsets.all(margin),
          child: Align(
            alignment: Alignment.topRight,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: minWidth,
                maxWidth: maxWidth,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.darkSurface.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderColor, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.45),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: (18 * scale).clamp(14.0, 24.0),
                    vertical: (14 * scale).clamp(10.0, 18.0),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (title.isNotEmpty) ...[
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: (14 * scale).clamp(12.0, 18.0),
                            fontWeight: FontWeight.w600,
                            color: palette.darkText,
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isExpired
                                ? Icons.timer_off_outlined
                                : Icons.timer_outlined,
                            color: accentColor,
                            size: (26 * scale).clamp(22.0, 36.0),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                formatted,
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: clockSize,
                                  fontWeight: FontWeight.w700,
                                  height: 1.05,
                                  color: isExpired
                                      ? AppColors.warningDark
                                      : Colors.white,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 5,
                          backgroundColor: palette.darkBorder.withValues(
                            alpha: 0.6,
                          ),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            accentColor,
                          ),
                        ),
                      ),
                      if (statusLabel != null) ...[
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: _StatusPill(
                            label: statusLabel!,
                            palette: palette,
                            isExpired: isExpired,
                            isPaused: isPaused,
                            fontSize: (13 * scale).clamp(11.0, 16.0),
                            horizontalPadding: 10,
                            verticalPadding: 4,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.palette,
    required this.isExpired,
    required this.isPaused,
    required this.fontSize,
    required this.horizontalPadding,
    required this.verticalPadding,
  });

  final String label;
  final AppPalette palette;
  final bool isExpired;
  final bool isPaused;
  final double fontSize;
  final double horizontalPadding;
  final double verticalPadding;

  @override
  Widget build(BuildContext context) {
    final backgroundColor = isExpired
        ? AppColors.warningDarkSurface
        : palette.darkBorder.withValues(alpha: 0.45);
    final foregroundColor = isExpired
        ? AppColors.warningDark
        : isPaused
        ? palette.accent
        : Colors.white;
    final borderColor = isExpired
        ? AppColors.warningDark.withValues(alpha: 0.6)
        : palette.darkBorder;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: verticalPadding,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          color: foregroundColor,
        ),
      ),
    );
  }
}

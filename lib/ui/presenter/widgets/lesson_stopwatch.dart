import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/ui/app_theme.dart';
import '../../../domain/entities/lesson_clock.dart';

const _goalPresets = <Duration>[
  Duration(minutes: 30),
  Duration(minutes: 45),
  Duration(minutes: 50),
  Duration(minutes: 60),
  Duration(minutes: 90),
];

enum _GoalStatus { normal, warning, exceeded }

sealed class _GoalMenuAction {
  const _GoalMenuAction();
}

final class _PresetGoalAction extends _GoalMenuAction {
  const _PresetGoalAction(this.duration);

  final Duration duration;
}

final class _CustomGoalAction extends _GoalMenuAction {
  const _CustomGoalAction();
}

final class _RemoveGoalAction extends _GoalMenuAction {
  const _RemoveGoalAction();
}

class LessonStopwatch extends StatefulWidget {
  const LessonStopwatch({super.key, this.now, this.initialGoal, this.clock});

  final DateTime Function()? now;
  final Duration? initialGoal;
  final LessonClock? clock;

  @override
  State<LessonStopwatch> createState() => _LessonStopwatchState();
}

class _LessonStopwatchState extends State<LessonStopwatch> {
  LessonClock? _localClock;
  LessonClock get _clock => widget.clock ?? _localClock!;
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    if (widget.clock == null) {
      _localClock = LessonClock(
        stopwatch: WidgetsBinding.instance.samplingClock.stopwatch(),
        goal: widget.initialGoal,
      )..setRunning(true);
    }
    _clock.addListener(_onClockChanged);
    _scheduleRefresh();
  }

  void _onClockChanged() {
    setState(() {});
    _scheduleRefresh();
  }

  void _scheduleRefresh() {
    _refresh?.cancel();
    final delay = _clock.running
        ? Duration(
            microseconds:
                Duration.microsecondsPerSecond -
                _clock.elapsed.inMicroseconds.remainder(
                  Duration.microsecondsPerSecond,
                ),
          )
        : const Duration(seconds: 1);
    _refresh = Timer(delay, () {
      if (!mounted) return;
      setState(() {});
      _scheduleRefresh();
    });
  }

  void _toggle() => _clock.setRunning(!_clock.running);

  void _reset() => _clock.reset();

  Future<void> _handleGoalAction(_GoalMenuAction action) async {
    switch (action) {
      case _PresetGoalAction(:final duration):
        _clock.setGoal(duration);
      case _RemoveGoalAction():
        _clock.setGoal(null);
      case _CustomGoalAction():
        final custom = await showDialog<Duration>(
          context: context,
          builder: (_) =>
              _CustomGoalDialog(initialMinutes: _clock.goal?.inMinutes),
        );
        if (!mounted || custom == null) return;
        _clock.setGoal(custom);
    }
  }

  String _twoDigits(int value) => value.toString().padLeft(2, '0');

  String _formatDuration(Duration duration) {
    final minutes = _twoDigits(duration.inMinutes.remainder(60));
    final seconds = _twoDigits(duration.inSeconds.remainder(60));
    return duration.inHours > 0
        ? '${duration.inHours}:$minutes:$seconds'
        : '$minutes:$seconds';
  }

  String _formatClock(DateTime time) =>
      '${_twoDigits(time.hour)}:${_twoDigits(time.minute)}';

  _GoalStatus _goalStatus(Duration elapsed, Duration? goal) {
    if (goal == null) return _GoalStatus.normal;
    final remaining = goal - elapsed;
    if (remaining <= Duration.zero) return _GoalStatus.exceeded;
    if (remaining <= const Duration(minutes: 5)) return _GoalStatus.warning;
    return _GoalStatus.normal;
  }

  String _goalTooltip(Duration elapsed, Duration goal) {
    final remaining = goal - elapsed;
    if (remaining > Duration.zero) {
      if (remaining < const Duration(minutes: 1)) {
        return 'Falta menos de 1 min';
      }
      final minutes = (remaining.inSeconds + 59) ~/ 60;
      return minutes == 1 ? 'Falta 1 min' : 'Faltam $minutes min';
    }
    if (remaining == Duration.zero) return 'Meta atingida';
    final exceeded = -remaining;
    if (exceeded < const Duration(minutes: 1)) {
      return 'Meta ultrapassada em menos de 1 min';
    }
    return 'Meta ultrapassada em ${exceeded.inMinutes} min';
  }

  String _stopwatchSemantics({
    required String elapsedText,
    required Duration elapsed,
    required Duration? goal,
    required _GoalStatus status,
  }) {
    if (goal == null) return 'Tempo de aula, $elapsedText';
    final goalText = _formatDuration(goal);
    final statusDetail = _goalTooltip(elapsed, goal);
    return switch (status) {
      _GoalStatus.normal =>
        'Tempo de aula, $elapsedText de $goalText. $statusDetail',
      _GoalStatus.warning =>
        'Atenção, reta final da meta. Tempo de aula, $elapsedText de $goalText. $statusDetail',
      _GoalStatus.exceeded =>
        elapsed == goal
            ? 'Meta atingida. Tempo de aula, $elapsedText de $goalText'
            : 'Tempo excedido. Tempo de aula, $elapsedText de $goalText. $statusDetail',
    };
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _clock.removeListener(_onClockChanged);
    _localClock?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final defaultColor = theme.colorScheme.onSurfaceVariant;
    final elapsed = _clock.elapsed;
    final currentTime = (widget.now ?? DateTime.now)();
    final clockText = _formatClock(currentTime);
    final elapsedText = _formatDuration(elapsed);
    final goal = _clock.goal;
    final goalText = goal != null ? _formatDuration(goal) : null;
    final status = _goalStatus(elapsed, goal);

    final Color stopwatchColor;
    final Color? pillBackground;
    final Color? pillBorder;
    switch (status) {
      case _GoalStatus.normal:
        stopwatchColor = defaultColor;
        pillBackground = null;
        pillBorder = null;
      case _GoalStatus.warning:
        stopwatchColor = isDark ? AppColors.warningDark : AppColors.warning;
        pillBackground = isDark
            ? AppColors.warningDarkSurface
            : AppColors.warningSurface;
        pillBorder = stopwatchColor.withValues(alpha: isDark ? 0.45 : 0.35);
      case _GoalStatus.exceeded:
        stopwatchColor = isDark ? theme.colorScheme.error : AppColors.danger;
        pillBackground = stopwatchColor.withValues(alpha: isDark ? 0.18 : 0.12);
        pillBorder = stopwatchColor.withValues(alpha: isDark ? 0.45 : 0.35);
    }

    final baseTextStyle = theme.textTheme.labelLarge?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final stopwatchStyle = baseTextStyle?.copyWith(
      color: stopwatchColor,
      fontWeight: status == _GoalStatus.normal ? null : FontWeight.w600,
    );

    final compactButtonStyle = IconButton.styleFrom(
      minimumSize: const Size(32, 32),
      fixedSize: const Size(32, 32),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    );

    final clockWidget = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.schedule, size: 15, color: defaultColor),
        const SizedBox(width: 4),
        Text(
          clockText,
          semanticsLabel: 'Hora atual, $clockText',
          style: baseTextStyle?.copyWith(color: defaultColor),
        ),
      ],
    );

    final stopwatchSemantics = _stopwatchSemantics(
      elapsedText: elapsedText,
      elapsed: elapsed,
      goal: goal,
      status: status,
    );

    Widget stopwatchReadout = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.timer_outlined, size: 15, color: stopwatchColor),
        const SizedBox(width: 4),
        if (goalText == null)
          Text(
            elapsedText,
            semanticsLabel: stopwatchSemantics,
            style: stopwatchStyle,
          )
        else
          Text.rich(
            TextSpan(
              text: elapsedText,
              children: [
                TextSpan(
                  text: ' / $goalText',
                  style: status == _GoalStatus.normal
                      ? stopwatchStyle?.copyWith(
                          color: stopwatchColor.withValues(alpha: 0.78),
                        )
                      : stopwatchStyle,
                ),
              ],
            ),
            semanticsLabel: stopwatchSemantics,
            style: stopwatchStyle,
          ),
      ],
    );

    if (pillBackground != null && pillBorder != null) {
      stopwatchReadout = Container(
        key: const ValueKey('lesson_stopwatch_goal_pill'),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: pillBackground,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: pillBorder),
        ),
        child: stopwatchReadout,
      );
    }

    stopwatchReadout = FittedBox(
      fit: BoxFit.scaleDown,
      child: stopwatchReadout,
    );

    if (goal != null) {
      stopwatchReadout = Tooltip(
        message: _goalTooltip(elapsed, goal),
        excludeFromSemantics: true,
        child: stopwatchReadout,
      );
    }

    final goalIconColor = status != _GoalStatus.normal
        ? stopwatchColor
        : (goal != null ? theme.colorScheme.primary : defaultColor);

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      runSpacing: 4,
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          runSpacing: 4,
          children: [
            clockWidget,
            ExcludeSemantics(
              child: Text(
                '·',
                style: baseTextStyle?.copyWith(color: defaultColor),
              ),
            ),
            stopwatchReadout,
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              style: compactButtonStyle,
              tooltip: _clock.running
                  ? 'Pausar cronômetro'
                  : 'Retomar cronômetro',
              icon: Icon(_clock.running ? Icons.pause : Icons.play_arrow),
              iconSize: 18,
              color: defaultColor,
              onPressed: _toggle,
            ),
            IconButton(
              style: compactButtonStyle,
              tooltip: 'Zerar cronômetro',
              icon: const Icon(Icons.restart_alt),
              iconSize: 18,
              color: defaultColor,
              onPressed: _reset,
            ),
            PopupMenuButton<_GoalMenuAction>(
              style: compactButtonStyle,
              padding: EdgeInsets.zero,
              tooltip: goal == null
                  ? 'Definir meta de duração'
                  : 'Alterar meta de duração',
              icon: Icon(
                goal == null ? Icons.flag_outlined : Icons.flag,
                color: goalIconColor,
              ),
              iconSize: 18,
              onSelected: _handleGoalAction,
              itemBuilder: (context) => [
                for (final preset in _goalPresets)
                  PopupMenuItem<_GoalMenuAction>(
                    value: _PresetGoalAction(preset),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 20,
                          child: goal == preset
                              ? Icon(
                                  Icons.check,
                                  size: 16,
                                  color: theme.colorScheme.primary,
                                )
                              : null,
                        ),
                        Text('${preset.inMinutes} min'),
                      ],
                    ),
                  ),
                const PopupMenuDivider(),
                const PopupMenuItem<_GoalMenuAction>(
                  value: _CustomGoalAction(),
                  child: Text('Personalizar…'),
                ),
                if (goal != null)
                  const PopupMenuItem<_GoalMenuAction>(
                    value: _RemoveGoalAction(),
                    child: Text('Remover meta'),
                  ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _CustomGoalDialog extends StatefulWidget {
  const _CustomGoalDialog({this.initialMinutes});

  final int? initialMinutes;

  @override
  State<_CustomGoalDialog> createState() => _CustomGoalDialogState();
}

class _CustomGoalDialogState extends State<_CustomGoalDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialMinutes?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed == null || parsed <= 0) {
      setState(() => _error = 'Informe um número maior que zero');
      return;
    }
    Navigator.of(context).pop(Duration(minutes: parsed));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Meta de duração'),
      content: SizedBox(
        width: 240,
        child: TextField(
          controller: _controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: 'Duração em minutos',
            hintText: 'Ex.: 50',
            suffixText: 'min',
            errorText: _error,
          ),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          onSubmitted: (_) => _submit(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Definir')),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../../../domain/entities/classroom_tools.dart';
import 'classroom_hands_section.dart';
import 'classroom_questions_section.dart';
import 'classroom_tools_panel.dart';

enum ClassroomToolTab { questions, hands, poll, snippets, timer }

/// Bundles presenter callbacks for all interactive classroom tools so they can
/// be shared cleanly between the right sidebar and the expanded pop-up window.
class ClassroomInteractionActions {
  const ClassroomInteractionActions({
    this.onSendSnippet,
    this.onRemoveSnippet,
    this.onClearSnippets,
    this.onStartActivityTimer,
    this.onToggleActivityTimerPause,
    this.onAddActivityTimerTime,
    this.onSetActivityTimerDisplayMode,
    this.onSetActivityTimerSoundEnabled,
    this.onClearActivityTimer,
    this.onStartQuickPoll,
    this.onTogglePollProjection,
    this.onTogglePollStudentResults,
    this.onCloseQuickPoll,
    this.onReopenQuickPoll,
    this.onResetQuickPollVotes,
    this.onRelaunchQuickPoll,
    this.onClearPollHistory,
    this.onClearQuickPoll,
    this.onSetQuestionsEnabled,
    this.onToggleQuestionAnswered,
    this.onToggleQuestionProjected,
    this.onClearProjectedQuestion,
    this.onRemoveQuestion,
    this.onClearAnsweredQuestions,
    this.onClearQuestions,
    this.onSetHandsEnabled,
    this.onToggleHandCalled,
    this.onLowerHand,
    this.onLowerAllHands,
    this.onJumpToSlide,
    this.onToggleInteractionSound,
  });

  final SharedSnippet? Function(String text)? onSendSnippet;
  final ValueChanged<String>? onRemoveSnippet;
  final VoidCallback? onClearSnippets;
  final StartActivityTimerCallback? onStartActivityTimer;
  final VoidCallback? onToggleActivityTimerPause;
  final ValueChanged<Duration>? onAddActivityTimerTime;
  final ValueChanged<TimerDisplayMode>? onSetActivityTimerDisplayMode;
  final ValueChanged<bool>? onSetActivityTimerSoundEnabled;
  final VoidCallback? onClearActivityTimer;
  final StartQuickPollCallback? onStartQuickPoll;
  final VoidCallback? onTogglePollProjection;
  final VoidCallback? onTogglePollStudentResults;
  final VoidCallback? onCloseQuickPoll;
  final VoidCallback? onReopenQuickPoll;
  final VoidCallback? onResetQuickPollVotes;
  final ValueChanged<QuickPoll>? onRelaunchQuickPoll;
  final VoidCallback? onClearPollHistory;
  final VoidCallback? onClearQuickPoll;
  final ValueChanged<bool>? onSetQuestionsEnabled;
  final ValueChanged<String>? onToggleQuestionAnswered;
  final ValueChanged<String>? onToggleQuestionProjected;
  final VoidCallback? onClearProjectedQuestion;
  final ValueChanged<String>? onRemoveQuestion;
  final VoidCallback? onClearAnsweredQuestions;
  final VoidCallback? onClearQuestions;
  final ValueChanged<bool>? onSetHandsEnabled;
  final ValueChanged<String>? onToggleHandCalled;
  final ValueChanged<String>? onLowerHand;
  final VoidCallback? onLowerAllHands;
  final ValueChanged<int>? onJumpToSlide;
  final VoidCallback? onToggleInteractionSound;
}

/// Opens a spacious, live-synced pop-up dialog with dedicated tabs for
/// Dúvidas, Levantar a mão, Enquete, Mural, and Tempo.
Future<void> showClassroomInteractionDialog({
  required BuildContext context,
  required ClassroomSnapshot fallback,
  required ClassroomInteractionActions actions,
  ClassroomToolTab initialTab = ClassroomToolTab.questions,
  Listenable? listenable,
  ClassroomSnapshot Function()? readClassroom,
  int Function()? readConnections,
  bool Function()? readSoundEnabled,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => _ClassroomInteractionDialog(
      fallback: fallback,
      actions: actions,
      initialTab: initialTab,
      listenable: listenable,
      readClassroom: readClassroom,
      readConnections: readConnections,
      readSoundEnabled: readSoundEnabled,
    ),
  );
}

class _ClassroomInteractionDialog extends StatefulWidget {
  const _ClassroomInteractionDialog({
    required this.fallback,
    required this.actions,
    required this.initialTab,
    this.listenable,
    this.readClassroom,
    this.readConnections,
    this.readSoundEnabled,
  });

  final ClassroomSnapshot fallback;
  final ClassroomInteractionActions actions;
  final ClassroomToolTab initialTab;
  final Listenable? listenable;
  final ClassroomSnapshot Function()? readClassroom;
  final int Function()? readConnections;
  final bool Function()? readSoundEnabled;

  @override
  State<_ClassroomInteractionDialog> createState() =>
      _ClassroomInteractionDialogState();
}

class _ClassroomInteractionDialogState
    extends State<_ClassroomInteractionDialog> {
  late ClassroomToolTab _tab = widget.initialTab;

  Widget _buildContent(BuildContext context) {
    final classroom = widget.readClassroom?.call() ?? widget.fallback;
    final connections = widget.readConnections?.call() ?? 0;
    final soundEnabled = widget.readSoundEnabled?.call() ?? true;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final palette = AppPalette.of(context);
    final dark = theme.brightness == Brightness.dark;
    final warningColor = dark ? AppColors.warningDark : AppColors.warning;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
          child: Row(
            children: [
              Icon(Icons.forum_outlined, size: 22, color: colors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Interação com a turma',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (connections > 0)
                      Text(
                        '$connections ${connections == 1 ? 'dispositivo conectado' : 'dispositivos conectados'}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.muted,
                        ),
                      ),
                  ],
                ),
              ),
              if (widget.actions.onToggleInteractionSound != null)
                IconButton(
                  tooltip: soundEnabled
                      ? 'Silenciar avisos de dúvidas e mãos'
                      : 'Ativar som de aviso para dúvidas e mãos',
                  onPressed: widget.actions.onToggleInteractionSound,
                  icon: Icon(
                    soundEnabled
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_off_outlined,
                    size: 20,
                    color: soundEnabled ? colors.primary : palette.muted,
                  ),
                ),
              IconButton(
                tooltip: 'Fechar',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _DialogTabChip(
                  icon: Icons.help_outline_rounded,
                  label: 'Dúvidas',
                  badge: classroom.pendingQuestionCount > 0
                      ? '${classroom.pendingQuestionCount}'
                      : null,
                  badgeColor: colors.primary,
                  selected: _tab == ClassroomToolTab.questions,
                  onTap: () =>
                      setState(() => _tab = ClassroomToolTab.questions),
                ),
                const SizedBox(width: 8),
                _DialogTabChip(
                  icon: Icons.pan_tool_outlined,
                  label: 'Mãos levantadas',
                  badge: classroom.raisedHandCount > 0
                      ? '${classroom.raisedHandCount}'
                      : null,
                  badgeColor: warningColor,
                  selected: _tab == ClassroomToolTab.hands,
                  onTap: () => setState(() => _tab = ClassroomToolTab.hands),
                ),
                const SizedBox(width: 8),
                _DialogTabChip(
                  icon: Icons.poll_outlined,
                  label: 'Enquete',
                  badge: classroom.poll != null
                      ? '${classroom.poll!.totalVotes}'
                      : null,
                  activeDot:
                      classroom.poll != null && classroom.poll!.totalVotes == 0,
                  selected: _tab == ClassroomToolTab.poll,
                  onTap: () => setState(() => _tab = ClassroomToolTab.poll),
                ),
                const SizedBox(width: 8),
                _DialogTabChip(
                  icon: Icons.send_outlined,
                  label: 'Mural',
                  badge: classroom.snippets.isNotEmpty
                      ? '${classroom.snippets.length}'
                      : null,
                  selected: _tab == ClassroomToolTab.snippets,
                  onTap: () => setState(() => _tab = ClassroomToolTab.snippets),
                ),
                const SizedBox(width: 8),
                _DialogTabChip(
                  icon: Icons.timer_outlined,
                  label: 'Tempo',
                  activeDot: classroom.timer != null,
                  selected: _tab == ClassroomToolTab.timer,
                  onTap: () => setState(() => _tab = ClassroomToolTab.timer),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Divider(height: 1, color: palette.border),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: switch (_tab) {
              ClassroomToolTab.questions => ClassroomQuestionsSection(
                questions: classroom.questions,
                enabled: classroom.questionsEnabled,
                onSetEnabled: widget.actions.onSetQuestionsEnabled,
                onToggleAnswered: widget.actions.onToggleQuestionAnswered,
                onToggleProjected: widget.actions.onToggleQuestionProjected,
                onClearProjected: widget.actions.onClearProjectedQuestion,
                onRemove: widget.actions.onRemoveQuestion,
                onClearAnswered: widget.actions.onClearAnsweredQuestions,
                onClearAll: widget.actions.onClearQuestions,
                onJumpToSlide: widget.actions.onJumpToSlide == null
                    ? null
                    : (index) {
                        widget.actions.onJumpToSlide!(index);
                        Navigator.of(context).pop();
                      },
              ),
              ClassroomToolTab.hands => ClassroomHandsSection(
                hands: classroom.raisedHands,
                enabled: classroom.handsEnabled,
                onSetEnabled: widget.actions.onSetHandsEnabled,
                onToggleCalled: widget.actions.onToggleHandCalled,
                onLowerHand: widget.actions.onLowerHand,
                onLowerAll: widget.actions.onLowerAllHands,
              ),
              ClassroomToolTab.poll => QuickPollToolSection(
                poll: classroom.poll,
                connections: connections,
                pollHistory: classroom.pollHistory,
                onStart: widget.actions.onStartQuickPoll,
                onToggleProjection: widget.actions.onTogglePollProjection,
                onToggleStudentResults:
                    widget.actions.onTogglePollStudentResults,
                onClose: widget.actions.onCloseQuickPoll,
                onReopen: widget.actions.onReopenQuickPoll,
                onResetVotes: widget.actions.onResetQuickPollVotes,
                onRelaunch: widget.actions.onRelaunchQuickPoll,
                onClearHistory: widget.actions.onClearPollHistory,
                onClear: widget.actions.onClearQuickPoll,
              ),
              ClassroomToolTab.snippets => SnippetToolSection(
                snippets: classroom.snippets,
                onSend: widget.actions.onSendSnippet,
                onRemove: widget.actions.onRemoveSnippet,
                onClear: widget.actions.onClearSnippets,
              ),
              ClassroomToolTab.timer => ActivityTimerToolSection(
                timer: classroom.timer,
                onStart: widget.actions.onStartActivityTimer,
                onTogglePause: widget.actions.onToggleActivityTimerPause,
                onAddTime: widget.actions.onAddActivityTimerTime,
                onSetDisplayMode: widget.actions.onSetActivityTimerDisplayMode,
                onSetSoundEnabled:
                    widget.actions.onSetActivityTimerSoundEnabled,
                onClear: widget.actions.onClearActivityTimer,
              ),
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 780,
          maxHeight: (screen.height * 0.84).clamp(380.0, 660.0),
        ),
        child: widget.listenable != null
            ? ListenableBuilder(
                listenable: widget.listenable!,
                builder: (context, _) => _buildContent(context),
              )
            : _buildContent(context),
      ),
    );
  }
}

class _DialogTabChip extends StatelessWidget {
  const _DialogTabChip({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge,
    this.badgeColor,
    this.activeDot = false,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? badge;
  final Color? badgeColor;
  final bool activeDot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final palette = AppPalette.of(context);
    final fg = selected ? colors.primary : palette.muted;
    final pillColor = badgeColor ?? colors.primary;

    return Material(
      color: selected
          ? colors.primary.withValues(alpha: 0.14)
          : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: selected
              ? colors.primary.withValues(alpha: 0.5)
              : palette.border.withValues(alpha: 0.8),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: fg),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? colors.onSurface : palette.muted,
                ),
              ),
              if (badge != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: pillColor,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badge!,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color:
                          ThemeData.estimateBrightnessForColor(pillColor) ==
                              Brightness.dark
                          ? Colors.white
                          : Colors.black,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ] else if (activeDot) ...[
                const SizedBox(width: 6),
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: colors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

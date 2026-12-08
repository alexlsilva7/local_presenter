import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/ui/app_theme.dart';
import '../../../domain/entities/classroom_tools.dart';
import '../../widgets/poll_result_animation.dart';
import 'classroom_hands_section.dart';
import 'classroom_interaction_dialog.dart';
import 'classroom_questions_section.dart';

typedef StartActivityTimerCallback = void Function({
  required Duration duration,
  String title,
  TimerDisplayMode displayMode,
  bool soundEnabled,
});

typedef StartQuickPollCallback = void Function(
  PollPreset preset, {
  String question,
  List<String>? customOptions,
  bool allowVoteChange,
  bool showResultsToStudents,
  bool showResultsOnProjection,
});

class ClassroomToolsCard extends StatefulWidget {
  const ClassroomToolsCard({
    super.key,
    required this.classroom,
    this.classroomListenable,
    this.readClassroom,
    this.connections = 0,
    this.embedded = false,
    this.initialTab = ClassroomToolTab.snippets,
    this.selectedTab,
    this.onTabChanged,
    this.interactionSoundEnabled = true,
    this.onOpenPopup,
    this.actions,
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
    this.onClearQuickPoll,
  });

  final ClassroomSnapshot classroom;
  final Listenable? classroomListenable;
  final ClassroomSnapshot Function()? readClassroom;
  final int connections;
  final bool embedded;
  final ClassroomToolTab initialTab;
  final ClassroomToolTab? selectedTab;
  final ValueChanged<ClassroomToolTab>? onTabChanged;
  final bool interactionSoundEnabled;
  final ValueChanged<ClassroomToolTab>? onOpenPopup;
  final ClassroomInteractionActions? actions;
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
  final VoidCallback? onClearQuickPoll;

  @override
  State<ClassroomToolsCard> createState() => _ClassroomToolsCardState();
}

class _ClassroomToolsCardState extends State<ClassroomToolsCard> {
  late ClassroomToolTab _internalTab = widget.selectedTab ?? widget.initialTab;
  TimerDisplayMode _defaultTimerMode = TimerDisplayMode.corner;
  bool _defaultSoundEnabled = true;

  ClassroomToolTab get _tab => widget.selectedTab ?? _internalTab;

  void _selectTab(ClassroomToolTab tab) {
    if (widget.onTabChanged != null) {
      widget.onTabChanged!(tab);
    } else {
      setState(() => _internalTab = tab);
    }
  }

  SharedSnippet? Function(String text)? get _onSendSnippet =>
      widget.actions?.onSendSnippet ?? widget.onSendSnippet;
  ValueChanged<String>? get _onRemoveSnippet =>
      widget.actions?.onRemoveSnippet ?? widget.onRemoveSnippet;
  VoidCallback? get _onClearSnippets =>
      widget.actions?.onClearSnippets ?? widget.onClearSnippets;
  StartActivityTimerCallback? get _onStartActivityTimer =>
      widget.actions?.onStartActivityTimer ?? widget.onStartActivityTimer;
  VoidCallback? get _onToggleActivityTimerPause =>
      widget.actions?.onToggleActivityTimerPause ??
      widget.onToggleActivityTimerPause;
  ValueChanged<Duration>? get _onAddActivityTimerTime =>
      widget.actions?.onAddActivityTimerTime ?? widget.onAddActivityTimerTime;
  ValueChanged<TimerDisplayMode>? get _onSetActivityTimerDisplayMode =>
      widget.actions?.onSetActivityTimerDisplayMode ??
      widget.onSetActivityTimerDisplayMode;
  ValueChanged<bool>? get _onSetActivityTimerSoundEnabled =>
      widget.actions?.onSetActivityTimerSoundEnabled ??
      widget.onSetActivityTimerSoundEnabled;
  VoidCallback? get _onClearActivityTimer =>
      widget.actions?.onClearActivityTimer ?? widget.onClearActivityTimer;
  StartQuickPollCallback? get _onStartQuickPoll =>
      widget.actions?.onStartQuickPoll ?? widget.onStartQuickPoll;
  VoidCallback? get _onTogglePollProjection =>
      widget.actions?.onTogglePollProjection ?? widget.onTogglePollProjection;
  VoidCallback? get _onTogglePollStudentResults =>
      widget.actions?.onTogglePollStudentResults ??
      widget.onTogglePollStudentResults;
  VoidCallback? get _onCloseQuickPoll =>
      widget.actions?.onCloseQuickPoll ?? widget.onCloseQuickPoll;
  VoidCallback? get _onClearQuickPoll =>
      widget.actions?.onClearQuickPoll ?? widget.onClearQuickPoll;

  bool get _hasQuestionsOrHands =>
      widget.actions?.onSetQuestionsEnabled != null ||
      widget.actions?.onSetHandsEnabled != null ||
      widget.classroom.questions.isNotEmpty ||
      widget.classroom.raisedHands.isNotEmpty;

  void _openDialog({
    required String title,
    double width = 340,
    required Widget Function(ClassroomSnapshot current) contentBuilder,
  }) {
    _showClassroomToolDialog(
      context: context,
      title: title,
      width: width,
      fallback: widget.classroom,
      listenable: widget.classroomListenable,
      readClassroom: widget.readClassroom,
      contentBuilder: contentBuilder,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final palette = AppPalette.of(context);
    final dark = theme.brightness == Brightness.dark;
    final warningColor = dark ? AppColors.warningDark : AppColors.warning;
    final classroom = widget.classroom;
    final timer = classroom.timer;
    final poll = classroom.poll;
    final pendingQuestions = classroom.pendingQuestionCount;
    final raisedHands = classroom.raisedHandCount;

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  'Interação com a turma',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            if (widget.actions?.onToggleInteractionSound != null)
              IconButton(
                tooltip: widget.interactionSoundEnabled
                    ? 'Silenciar avisos de dúvidas e mãos'
                    : 'Ativar som de aviso para dúvidas e mãos',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                padding: EdgeInsets.zero,
                onPressed: widget.actions!.onToggleInteractionSound,
                icon: Icon(
                  widget.interactionSoundEnabled
                      ? Icons.notifications_active_outlined
                      : Icons.notifications_off_outlined,
                  size: 16,
                  color: widget.interactionSoundEnabled
                      ? colors.primary
                      : palette.muted,
                ),
              ),
            if (widget.onOpenPopup != null)
              IconButton(
                tooltip: 'Abrir em janela pop-up',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                padding: EdgeInsets.zero,
                onPressed: () => widget.onOpenPopup!(_tab),
                icon: Icon(
                  Icons.open_in_new_rounded,
                  size: 16,
                  color: palette.muted,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (_hasQuestionsOrHands) ...[
          Row(
            children: [
              Expanded(
                child: _TabPill(
                  icon: Icons.help_outline_rounded,
                  label: 'Dúvidas',
                  badge: pendingQuestions > 0 ? '$pendingQuestions' : null,
                  selected: _tab == ClassroomToolTab.questions,
                  onTap: () => _selectTab(ClassroomToolTab.questions),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _TabPill(
                  icon: Icons.pan_tool_outlined,
                  label: 'Mãos',
                  badge: raisedHands > 0 ? '$raisedHands' : null,
                  badgeColor: warningColor,
                  selected: _tab == ClassroomToolTab.hands,
                  onTap: () => _selectTab(ClassroomToolTab.hands),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _TabPill(
                  icon: Icons.poll_outlined,
                  label: 'Enquete',
                  badge: poll != null ? '${poll.totalVotes}' : null,
                  activeDot: poll != null && poll.totalVotes == 0,
                  selected: _tab == ClassroomToolTab.poll,
                  onTap: () => _selectTab(ClassroomToolTab.poll),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: _TabPill(
                  icon: Icons.send_outlined,
                  label: 'Mural',
                  badge: classroom.snippets.isEmpty
                      ? null
                      : '${classroom.snippets.length}',
                  selected: _tab == ClassroomToolTab.snippets,
                  onTap: () => _selectTab(ClassroomToolTab.snippets),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _TabPill(
                  icon: Icons.timer_outlined,
                  label: 'Tempo',
                  activeDot: timer != null,
                  selected: _tab == ClassroomToolTab.timer,
                  onTap: () => _selectTab(ClassroomToolTab.timer),
                ),
              ),
            ],
          ),
        ] else
          Row(
            children: [
              Expanded(
                child: _TabPill(
                  icon: Icons.send_outlined,
                  label: 'Mural',
                  badge: classroom.snippets.isEmpty
                      ? null
                      : '${classroom.snippets.length}',
                  selected: _tab == ClassroomToolTab.snippets,
                  onTap: () => _selectTab(ClassroomToolTab.snippets),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _TabPill(
                  icon: Icons.timer_outlined,
                  label: 'Tempo',
                  activeDot: timer != null,
                  selected: _tab == ClassroomToolTab.timer,
                  onTap: () => _selectTab(ClassroomToolTab.timer),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _TabPill(
                  icon: Icons.poll_outlined,
                  label: 'Enquete',
                  badge: poll != null ? '${poll.totalVotes}' : null,
                  activeDot: poll != null && poll.totalVotes == 0,
                  selected: _tab == ClassroomToolTab.poll,
                  onTap: () => _selectTab(ClassroomToolTab.poll),
                ),
              ),
            ],
          ),
        if (timer != null && _tab != ClassroomToolTab.timer) ...[
          const SizedBox(height: 8),
          _MiniTimerBanner(
            timer: timer,
            onTap: () => _selectTab(ClassroomToolTab.timer),
          ),
        ],
        if (poll != null && _tab != ClassroomToolTab.poll) ...[
          const SizedBox(height: 6),
          _MiniPollBanner(
            poll: poll,
            onTap: () => _selectTab(ClassroomToolTab.poll),
          ),
        ],
        const SizedBox(height: 10),
        Divider(height: 1, color: palette.border.withValues(alpha: 0.7)),
        const SizedBox(height: 10),
        switch (_tab) {
          ClassroomToolTab.questions => ClassroomQuestionsSection(
            questions: classroom.questions,
            enabled: classroom.questionsEnabled,
            compact: true,
            onSetEnabled: widget.actions?.onSetQuestionsEnabled,
            onToggleAnswered: widget.actions?.onToggleQuestionAnswered,
            onToggleProjected: widget.actions?.onToggleQuestionProjected,
            onClearProjected: widget.actions?.onClearProjectedQuestion,
            onRemove: widget.actions?.onRemoveQuestion,
            onClearAnswered: widget.actions?.onClearAnsweredQuestions,
            onClearAll: widget.actions?.onClearQuestions,
            onJumpToSlide: widget.actions?.onJumpToSlide,
          ),
          ClassroomToolTab.hands => ClassroomHandsSection(
            hands: classroom.raisedHands,
            enabled: classroom.handsEnabled,
            compact: true,
            onSetEnabled: widget.actions?.onSetHandsEnabled,
            onToggleCalled: widget.actions?.onToggleHandCalled,
            onLowerHand: widget.actions?.onLowerHand,
            onLowerAll: widget.actions?.onLowerAllHands,
          ),
          ClassroomToolTab.snippets => _SidebarSnippetPanel(
            snippets: classroom.snippets,
            onOpenComposer: _onSendSnippet == null
                ? null
                : () => _openDialog(
                    title: 'Enviar para a turma',
                    contentBuilder: (current) => SnippetToolSection(
                      snippets: current.snippets,
                      autofocus: true,
                      onSend: _onSendSnippet,
                      onRemove: _onRemoveSnippet,
                      onClear: _onClearSnippets,
                    ),
                  ),
            onRemove: _onRemoveSnippet,
            onClear: _onClearSnippets,
          ),
          ClassroomToolTab.timer =>
            timer != null
                ? ActivityTimerToolSection(
                    timer: timer,
                    onStart: _onStartActivityTimer,
                    onTogglePause: _onToggleActivityTimerPause,
                    onAddTime: _onAddActivityTimerTime,
                    onSetDisplayMode: _onSetActivityTimerDisplayMode,
                    onSetSoundEnabled: _onSetActivityTimerSoundEnabled,
                    onClear: _onClearActivityTimer,
                  )
                : _SidebarTimerQuickStart(
                    displayMode: _defaultTimerMode,
                    soundEnabled: _defaultSoundEnabled,
                    onDisplayModeChanged: (mode) =>
                        setState(() => _defaultTimerMode = mode),
                    onSoundEnabledChanged: (enabled) =>
                        setState(() => _defaultSoundEnabled = enabled),
                    onQuickStart: _onStartActivityTimer == null
                        ? null
                        : (minutes) => _onStartActivityTimer!(
                            duration: Duration(minutes: minutes),
                            displayMode: _defaultTimerMode,
                            soundEnabled: _defaultSoundEnabled,
                          ),
                    onOpenCustom: _onStartActivityTimer == null
                        ? null
                        : () => _openDialog(
                            title: 'Temporizador',
                            contentBuilder: (current) =>
                                ActivityTimerToolSection(
                                  timer: current.timer,
                                  onStart: _onStartActivityTimer,
                                  onTogglePause: _onToggleActivityTimerPause,
                                  onAddTime: _onAddActivityTimerTime,
                                  onSetDisplayMode:
                                      _onSetActivityTimerDisplayMode,
                                  onSetSoundEnabled:
                                      _onSetActivityTimerSoundEnabled,
                                  onClear: _onClearActivityTimer,
                                ),
                          ),
                  ),
          ClassroomToolTab.poll =>
            poll != null
                ? QuickPollToolSection(
                    poll: poll,
                    connections: widget.connections,
                    pollHistory: classroom.pollHistory,
                    onStart: _onStartQuickPoll,
                    onToggleProjection: _onTogglePollProjection,
                    onToggleStudentResults: _onTogglePollStudentResults,
                    onClose: _onCloseQuickPoll,
                    onReopen: widget.actions?.onReopenQuickPoll,
                    onResetVotes: widget.actions?.onResetQuickPollVotes,
                    onRelaunch: widget.actions?.onRelaunchQuickPoll,
                    onClearHistory: widget.actions?.onClearPollHistory,
                    onClear: _onClearQuickPoll,
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _SidebarPollQuickStart(
                        onStartPreset: _onStartQuickPoll == null
                            ? null
                            : (preset) => _onStartQuickPoll!(preset),
                        onOpenCustom: _onStartQuickPoll == null
                            ? null
                            : () => _openDialog(
                                title: 'Enquete relâmpago',
                                width: 460,
                                contentBuilder: (current) =>
                                    QuickPollToolSection(
                                      poll: current.poll,
                                      connections: widget.connections,
                                      pollHistory: current.pollHistory,
                                      onStart: _onStartQuickPoll,
                                      onToggleProjection:
                                          _onTogglePollProjection,
                                      onToggleStudentResults:
                                          _onTogglePollStudentResults,
                                      onClose: _onCloseQuickPoll,
                                      onReopen:
                                          widget.actions?.onReopenQuickPoll,
                                      onResetVotes:
                                          widget.actions?.onResetQuickPollVotes,
                                      onRelaunch:
                                          widget.actions?.onRelaunchQuickPoll,
                                      onClearHistory:
                                          widget.actions?.onClearPollHistory,
                                      onClear: _onClearQuickPoll,
                                    ),
                              ),
                      ),
                      if (classroom.pollHistory.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _PollHistoryList(
                          history: classroom.pollHistory,
                          onRelaunch: widget.actions?.onRelaunchQuickPoll,
                          onClear: widget.actions?.onClearPollHistory,
                        ),
                      ],
                    ],
                  ),
        },
      ],
    );

    if (widget.embedded) {
      return body;
    }

    return Material(
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: theme.dividerColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: const EdgeInsets.all(12), child: body),
    );
  }
}

void _showClassroomToolDialog({
  required BuildContext context,
  required String title,
  double width = 340,
  required ClassroomSnapshot fallback,
  required Listenable? listenable,
  required ClassroomSnapshot Function()? readClassroom,
  required Widget Function(ClassroomSnapshot current) contentBuilder,
}) {
  showDialog<void>(
    context: context,
    builder: (context) {
      Widget body() =>
          contentBuilder(readClassroom != null ? readClassroom() : fallback);
      return AlertDialog(
        scrollable: true,
        title: Text(title),
        content: SizedBox(
          width: width,
          child: listenable != null
              ? ListenableBuilder(
                  listenable: listenable,
                  builder: (_, _) => body(),
                )
              : body(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fechar'),
          ),
        ],
      );
    },
  );
}

class _SidebarSnippetPanel extends StatelessWidget {
  const _SidebarSnippetPanel({
    required this.snippets,
    this.onOpenComposer,
    this.onRemove,
    this.onClear,
  });

  final List<SharedSnippet> snippets;
  final VoidCallback? onOpenComposer;
  final ValueChanged<String>? onRemove;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FilledButton.tonalIcon(
          onPressed: onOpenComposer,
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 38),
            padding: const EdgeInsets.symmetric(horizontal: 12),
          ),
          icon: const Icon(Icons.send_rounded, size: 16),
          label: const Text('Enviar para a turma'),
        ),
        const SizedBox(height: 8),
        if (snippets.isEmpty)
          Text(
            'Envie links, comandos ou avisos para aparecerem na hora no celular dos alunos.',
            style: theme.textTheme.bodySmall?.copyWith(color: palette.muted),
          )
        else
          _SnippetHistoryList(
            snippets: snippets,
            onRemove: onRemove,
            onClear: onClear,
          ),
      ],
    );
  }
}

class _SidebarTimerQuickStart extends StatelessWidget {
  const _SidebarTimerQuickStart({
    required this.displayMode,
    required this.soundEnabled,
    required this.onDisplayModeChanged,
    required this.onSoundEnabledChanged,
    this.onQuickStart,
    this.onOpenCustom,
  });

  final TimerDisplayMode displayMode;
  final bool soundEnabled;
  final ValueChanged<TimerDisplayMode> onDisplayModeChanged;
  final ValueChanged<bool> onSoundEnabledChanged;
  final ValueChanged<int>? onQuickStart;
  final VoidCallback? onOpenCustom;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Iniciar rapidamente',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final minutes in const [2, 5, 10, 15])
              FilledButton.tonal(
                onPressed: onQuickStart == null
                    ? null
                    : () => onQuickStart!(minutes),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  visualDensity: VisualDensity.compact,
                ),
                child: Text('$minutes min'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChip(
              label: const Text('Selo no canto'),
              selected: displayMode == TimerDisplayMode.corner,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onSelected: (_) => onDisplayModeChanged(TimerDisplayMode.corner),
            ),
            ChoiceChip(
              label: const Text('Tela cheia'),
              selected: displayMode == TimerDisplayMode.fullscreen,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onSelected: (_) =>
                  onDisplayModeChanged(TimerDisplayMode.fullscreen),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text('Som ao terminar', style: theme.textTheme.bodySmall),
            ),
            Switch(value: soundEnabled, onChanged: onSoundEnabledChanged),
          ],
        ),
        const SizedBox(height: 4),
        OutlinedButton.icon(
          onPressed: onOpenCustom,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 36),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            visualDensity: VisualDensity.compact,
          ),
          icon: const Icon(Icons.tune, size: 16),
          label: const Text('Título ou tempo personalizado'),
        ),
      ],
    );
  }
}

class _SidebarPollQuickStart extends StatelessWidget {
  const _SidebarPollQuickStart({this.onStartPreset, this.onOpenCustom});

  final ValueChanged<PollPreset>? onStartPreset;
  final VoidCallback? onOpenCustom;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FilledButton.tonalIcon(
          onPressed: onOpenCustom,
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 38),
            padding: const EdgeInsets.symmetric(horizontal: 12),
          ),
          icon: const Icon(Icons.tune, size: 16),
          label: const Text('Configurar enquete'),
        ),
        const SizedBox(height: 10),
        Text(
          'Modelos rápidos',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 6),
        for (final preset in const [
          PollPreset.yesNo,
          PollPreset.abcd,
          PollPreset.pulse,
        ]) ...[
          OutlinedButton(
            onPressed: onStartPreset == null
                ? null
                : () => onStartPreset!(preset),
            style: OutlinedButton.styleFrom(
              alignment: Alignment.centerLeft,
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
            child: Text(
              preset.label,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (preset != PollPreset.pulse) const SizedBox(height: 6),
        ],
      ],
    );
  }
}

class ClassroomToolsCompactBar extends StatefulWidget {
  const ClassroomToolsCompactBar({
    super.key,
    required this.classroom,
    this.compactIcons = false,
    this.classroomListenable,
    this.readClassroom,
    this.onOpenInteractionPopup,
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
    this.onClearQuickPoll,
  });

  final ClassroomSnapshot classroom;
  final bool compactIcons;
  final Listenable? classroomListenable;
  final ClassroomSnapshot Function()? readClassroom;
  final ValueChanged<ClassroomToolTab>? onOpenInteractionPopup;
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
  final VoidCallback? onClearQuickPoll;

  @override
  State<ClassroomToolsCompactBar> createState() =>
      _ClassroomToolsCompactBarState();
}

class _ClassroomToolsCompactBarState extends State<ClassroomToolsCompactBar> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(ClassroomToolsCompactBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.classroom.timer?.status != widget.classroom.timer?.status ||
        oldWidget.classroom.timer?.id != widget.classroom.timer?.id) {
      _syncTicker();
    }
  }

  void _syncTicker() {
    if (widget.classroom.timer?.status == TimerStatus.running) {
      _ticker ??= Timer.periodic(const Duration(milliseconds: 500), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _openSnippets() => _showClassroomToolDialog(
    context: context,
    title: 'Enviar para a turma',
    fallback: widget.classroom,
    listenable: widget.classroomListenable,
    readClassroom: widget.readClassroom,
    contentBuilder: (current) => SnippetToolSection(
      snippets: current.snippets,
      autofocus: true,
      onSend: widget.onSendSnippet,
      onRemove: widget.onRemoveSnippet,
      onClear: widget.onClearSnippets,
    ),
  );

  void _openTimer() => _showClassroomToolDialog(
    context: context,
    title: 'Temporizador',
    fallback: widget.classroom,
    listenable: widget.classroomListenable,
    readClassroom: widget.readClassroom,
    contentBuilder: (current) => ActivityTimerToolSection(
      timer: current.timer,
      onStart: widget.onStartActivityTimer,
      onTogglePause: widget.onToggleActivityTimerPause,
      onAddTime: widget.onAddActivityTimerTime,
      onSetDisplayMode: widget.onSetActivityTimerDisplayMode,
      onSetSoundEnabled: widget.onSetActivityTimerSoundEnabled,
      onClear: widget.onClearActivityTimer,
    ),
  );

  void _openPoll() => _showClassroomToolDialog(
    context: context,
    title: 'Enquete relâmpago',
    width: 440,
    fallback: widget.classroom,
    listenable: widget.classroomListenable,
    readClassroom: widget.readClassroom,
    contentBuilder: (current) => QuickPollToolSection(
      poll: current.poll,
      onStart: widget.onStartQuickPoll,
      onToggleProjection: widget.onTogglePollProjection,
      onToggleStudentResults: widget.onTogglePollStudentResults,
      onClose: widget.onCloseQuickPoll,
      onClear: widget.onClearQuickPoll,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final classroom = widget.classroom;
    final timer = classroom.timer;
    final poll = classroom.poll;
    final snippetCount = classroom.snippets.length;
    final pendingQuestions = classroom.pendingQuestionCount;
    final raisedHands = classroom.raisedHandCount;
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final warningColor = dark ? AppColors.warningDark : AppColors.warning;

    if (widget.compactIcons) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.onOpenInteractionPopup != null) ...[
            IconButton.outlined(
              tooltip: pendingQuestions > 0
                  ? 'Dúvidas ($pendingQuestions)'
                  : 'Dúvidas',
              onPressed: () =>
                  widget.onOpenInteractionPopup!(ClassroomToolTab.questions),
              isSelected: pendingQuestions > 0,
              icon: Badge(
                isLabelVisible: pendingQuestions > 0,
                label: Text('$pendingQuestions'),
                child: Icon(
                  Icons.help_outline_rounded,
                  size: 18,
                  color: pendingQuestions > 0 ? colors.primary : null,
                ),
              ),
            ),
            const SizedBox(width: 4),
            IconButton.outlined(
              tooltip: raisedHands > 0
                  ? 'Mãos levantadas ($raisedHands)'
                  : 'Mãos levantadas',
              onPressed: () =>
                  widget.onOpenInteractionPopup!(ClassroomToolTab.hands),
              isSelected: raisedHands > 0,
              icon: Badge(
                isLabelVisible: raisedHands > 0,
                backgroundColor: warningColor,
                label: Text('$raisedHands'),
                child: Icon(
                  Icons.pan_tool_outlined,
                  size: 18,
                  color: raisedHands > 0 ? warningColor : null,
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
          IconButton.outlined(
            tooltip: snippetCount > 0
                ? 'Enviar para a turma ($snippetCount)'
                : 'Enviar para a turma',
            onPressed: widget.onOpenInteractionPopup != null
                ? () =>
                      widget.onOpenInteractionPopup!(ClassroomToolTab.snippets)
                : _openSnippets,
            icon: Badge(
              isLabelVisible: snippetCount > 0,
              label: Text('$snippetCount'),
              child: const Icon(Icons.send_outlined, size: 18),
            ),
          ),
          const SizedBox(width: 4),
          IconButton.outlined(
            tooltip: timer != null
                ? 'Temporizador · ${timer.formattedRemaining()}'
                : 'Temporizador',
            onPressed: widget.onOpenInteractionPopup != null
                ? () => widget.onOpenInteractionPopup!(ClassroomToolTab.timer)
                : _openTimer,
            isSelected: timer != null,
            icon: Icon(
              Icons.timer_outlined,
              size: 18,
              color: timer != null ? colors.primary : null,
            ),
          ),
          const SizedBox(width: 4),
          IconButton.outlined(
            tooltip: poll != null
                ? 'Enquete (${poll.totalVotes})'
                : 'Enquete relâmpago',
            onPressed: widget.onOpenInteractionPopup != null
                ? () => widget.onOpenInteractionPopup!(ClassroomToolTab.poll)
                : _openPoll,
            isSelected: poll != null,
            icon: Badge(
              isLabelVisible: poll != null,
              label: Text('${poll?.totalVotes ?? 0}'),
              child: Icon(
                Icons.poll_outlined,
                size: 18,
                color: poll != null ? colors.primary : null,
              ),
            ),
          ),
        ],
      );
    }

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (widget.onOpenInteractionPopup != null) ...[
          OutlinedButton.icon(
            onPressed: () =>
                widget.onOpenInteractionPopup!(ClassroomToolTab.questions),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              backgroundColor: pendingQuestions > 0
                  ? colors.primary.withValues(alpha: 0.1)
                  : null,
              side: pendingQuestions > 0
                  ? BorderSide(color: colors.primary)
                  : null,
            ),
            icon: Icon(
              Icons.help_outline_rounded,
              size: 17,
              color: pendingQuestions > 0 ? colors.primary : null,
            ),
            label: Text(
              pendingQuestions > 0 ? 'Dúvidas ($pendingQuestions)' : 'Dúvidas',
            ),
          ),
          OutlinedButton.icon(
            onPressed: () =>
                widget.onOpenInteractionPopup!(ClassroomToolTab.hands),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              backgroundColor: raisedHands > 0
                  ? warningColor.withValues(alpha: 0.14)
                  : null,
              side: raisedHands > 0 ? BorderSide(color: warningColor) : null,
            ),
            icon: Icon(
              Icons.pan_tool_outlined,
              size: 17,
              color: raisedHands > 0 ? warningColor : null,
            ),
            label: Text(
              raisedHands > 0 ? 'Mãos ($raisedHands)' : 'Mãos',
              style: raisedHands > 0
                  ? TextStyle(
                      color: warningColor,
                      fontWeight: FontWeight.w600,
                    )
                  : null,
            ),
          ),
        ],
        OutlinedButton.icon(
          onPressed: widget.onOpenInteractionPopup != null
              ? () => widget.onOpenInteractionPopup!(ClassroomToolTab.snippets)
              : _openSnippets,
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          ),
          icon: const Icon(Icons.send_outlined, size: 17),
          label: Text(
            snippetCount > 0 ? 'Mural ($snippetCount)' : 'Mural',
          ),
        ),
        OutlinedButton.icon(
          onPressed: widget.onOpenInteractionPopup != null
              ? () => widget.onOpenInteractionPopup!(ClassroomToolTab.timer)
              : _openTimer,
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            backgroundColor: timer != null
                ? colors.primary.withValues(alpha: 0.1)
                : null,
            side: timer != null ? BorderSide(color: colors.primary) : null,
          ),
          icon: Icon(
            Icons.timer_outlined,
            size: 17,
            color: timer != null ? colors.primary : null,
          ),
          label: Text(
            timer != null ? timer.formattedRemaining() : 'Tempo',
            style: timer != null
                ? TextStyle(
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  )
                : null,
          ),
        ),
        OutlinedButton.icon(
          onPressed: widget.onOpenInteractionPopup != null
              ? () => widget.onOpenInteractionPopup!(ClassroomToolTab.poll)
              : _openPoll,
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            backgroundColor: poll != null
                ? colors.primary.withValues(alpha: 0.1)
                : null,
            side: poll != null ? BorderSide(color: colors.primary) : null,
          ),
          icon: Icon(
            Icons.poll_outlined,
            size: 17,
            color: poll != null ? colors.primary : null,
          ),
          label: Text(
            poll != null ? 'Enquete (${poll.totalVotes})' : 'Enquete',
            style: poll != null
                ? TextStyle(
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  )
                : null,
          ),
        ),
      ],
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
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

    return Semantics(
      selected: selected,
      button: true,
      label: badge != null ? '$label ($badge)' : label,
      child: Material(
        color: selected
            ? colors.primary.withValues(alpha: 0.12)
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: selected
                ? colors.primary.withValues(alpha: 0.5)
                : theme.dividerColor,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 15, color: fg),
                    if (badge != null) ...[
                      const SizedBox(width: 3),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: badgeColor ?? colors.primary,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          badge!,
                          style: TextStyle(
                            color: badgeColor == null
                                ? colors.onPrimary
                                : ThemeData.estimateBrightnessForColor(
                                        badgeColor!,
                                      ) ==
                                      Brightness.dark
                                ? Colors.white
                                : Colors.black,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ] else if (activeDot) ...[
                      const SizedBox(width: 3),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: colors.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniTimerBanner extends StatefulWidget {
  const _MiniTimerBanner({required this.timer, required this.onTap});

  final ActivityTimer timer;
  final VoidCallback onTap;

  @override
  State<_MiniTimerBanner> createState() => _MiniTimerBannerState();
}

class _MiniTimerBannerState extends State<_MiniTimerBanner> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(_MiniTimerBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.timer.status != widget.timer.status ||
        oldWidget.timer.id != widget.timer.id) {
      _syncTicker();
    }
  }

  void _syncTicker() {
    if (widget.timer.status == TimerStatus.running) {
      _ticker ??= Timer.periodic(const Duration(milliseconds: 500), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final finished = widget.timer.status == TimerStatus.finished;
    final paused = widget.timer.status == TimerStatus.paused;
    final fg = finished
        ? AppColors.danger
        : paused
        ? AppColors.warning
        : colors.primary;

    return Material(
      color: fg.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            children: [
              Icon(Icons.timer_outlined, size: 15, color: fg),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  widget.timer.title.isNotEmpty
                      ? widget.timer.title
                      : finished
                      ? 'Tempo encerrado'
                      : paused
                      ? 'Pausado'
                      : 'Temporizador',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                widget.timer.formattedRemaining(),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: fg,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniPollBanner extends StatelessWidget {
  const _MiniPollBanner({required this.poll, required this.onTap});

  final QuickPoll poll;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.primary.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            children: [
              Icon(Icons.poll_outlined, size: 15, color: colors.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  poll.question,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${poll.totalVotes} ${poll.totalVotes == 1 ? 'voto' : 'votos'}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: colors.primary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SnippetHistoryList extends StatelessWidget {
  const _SnippetHistoryList({
    required this.snippets,
    this.onRemove,
    this.onClear,
    this.onCopied,
  });

  final List<SharedSnippet> snippets;
  final ValueChanged<String>? onRemove;
  final VoidCallback? onClear;
  final VoidCallback? onCopied;

  Future<void> _copy(SharedSnippet snippet) async {
    await Clipboard.setData(
      ClipboardData(text: snippet.url ?? snippet.content),
    );
    onCopied?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final dark = theme.brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Enviados (${snippets.length})',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: palette.muted,
                ),
              ),
            ),
            if (onClear != null)
              TextButton(
                onPressed: onClear,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  visualDensity: VisualDensity.compact,
                  foregroundColor: palette.muted,
                ),
                child: const Text('Limpar', style: TextStyle(fontSize: 12)),
              ),
          ],
        ),
        const SizedBox(height: 4),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 200),
          child: SingleChildScrollView(
            primary: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < snippets.length; i++) ...[
                  if (i > 0) const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
                    decoration: BoxDecoration(
                      color: dark ? palette.darkSurface : palette.canvas,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: theme.dividerColor),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(
                            snippets[i].isLink
                                ? Icons.link
                                : Icons.notes_outlined,
                            size: 16,
                            color: snippets[i].isLink
                                ? theme.colorScheme.primary
                                : palette.muted,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Tooltip(
                            message: snippets[i].content,
                            child: Text(
                              snippets[i].content,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Copiar',
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(
                            minWidth: 30,
                            minHeight: 30,
                          ),
                          padding: EdgeInsets.zero,
                          onPressed: () => _copy(snippets[i]),
                          icon: const Icon(Icons.copy_outlined, size: 15),
                        ),
                        if (onRemove != null)
                          IconButton(
                            tooltip: 'Remover',
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(
                              minWidth: 30,
                              minHeight: 30,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: () => onRemove!(snippets[i].id),
                            icon: const Icon(Icons.close, size: 15),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class SnippetToolSection extends StatefulWidget {
  const SnippetToolSection({
    super.key,
    required this.snippets,
    this.autofocus = false,
    this.onSend,
    this.onRemove,
    this.onClear,
  });

  final List<SharedSnippet> snippets;
  final bool autofocus;
  final SharedSnippet? Function(String text)? onSend;
  final ValueChanged<String>? onRemove;
  final VoidCallback? onClear;

  @override
  State<SnippetToolSection> createState() => _SnippetToolSectionState();
}

class _SnippetToolSectionState extends State<SnippetToolSection> {
  final _controller = TextEditingController();
  Timer? _feedbackTimer;
  String? _feedback;

  @override
  void dispose() {
    _feedbackTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty || widget.onSend == null) return;
    final sent = widget.onSend!(text);
    if (sent != null) {
      _controller.clear();
      _showFeedback('Enviado para a turma');
    }
  }

  void _showFeedback(String message) {
    _feedbackTimer?.cancel();
    setState(() => _feedback = message);
    _feedbackTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _feedback = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final dark = theme.brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _controller,
          autofocus: widget.autofocus,
          minLines: 1,
          maxLines: 3,
          textInputAction: TextInputAction.send,
          onSubmitted: (_) => _submit(),
          style: theme.textTheme.bodySmall,
          decoration: const InputDecoration(
            hintText: 'Cole um link, comando ou trecho…',
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: widget.onSend == null ? null : _submit,
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 38),
            padding: const EdgeInsets.symmetric(horizontal: 12),
          ),
          icon: const Icon(Icons.send_rounded, size: 16),
          label: const Text('Enviar'),
        ),
        if (_feedback != null) ...[
          const SizedBox(height: 6),
          Semantics(
            liveRegion: true,
            child: Row(
              children: [
                Icon(
                  Icons.check_circle_outline,
                  size: 14,
                  color: dark ? AppColors.connectedDark : AppColors.connected,
                ),
                const SizedBox(width: 4),
                Text(
                  _feedback!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: dark ? AppColors.connectedDark : AppColors.connected,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        if (widget.snippets.isEmpty)
          Text(
            'Links, códigos ou avisos enviados aqui aparecem na hora para os alunos.',
            style: theme.textTheme.bodySmall?.copyWith(color: palette.muted),
          )
        else
          _SnippetHistoryList(
            snippets: widget.snippets,
            onRemove: widget.onRemove,
            onClear: widget.onClear,
            onCopied: () {
              if (mounted) _showFeedback('Copiado');
            },
          ),
      ],
    );
  }
}

class ActivityTimerToolSection extends StatefulWidget {
  const ActivityTimerToolSection({
    super.key,
    required this.timer,
    this.onStart,
    this.onTogglePause,
    this.onAddTime,
    this.onSetDisplayMode,
    this.onSetSoundEnabled,
    this.onClear,
  });

  final ActivityTimer? timer;
  final StartActivityTimerCallback? onStart;
  final VoidCallback? onTogglePause;
  final ValueChanged<Duration>? onAddTime;
  final ValueChanged<TimerDisplayMode>? onSetDisplayMode;
  final ValueChanged<bool>? onSetSoundEnabled;
  final VoidCallback? onClear;

  @override
  State<ActivityTimerToolSection> createState() =>
      _ActivityTimerToolSectionState();
}

class _ActivityTimerToolSectionState extends State<ActivityTimerToolSection> {
  final _titleController = TextEditingController();
  final _customMinutesController = TextEditingController();
  TimerDisplayMode _displayMode = TimerDisplayMode.corner;
  bool _soundEnabled = true;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(ActivityTimerToolSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.timer?.status != widget.timer?.status ||
        oldWidget.timer?.id != widget.timer?.id) {
      _syncTicker();
    }
  }

  void _syncTicker() {
    if (widget.timer?.status == TimerStatus.running) {
      _ticker ??= Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _titleController.dispose();
    _customMinutesController.dispose();
    super.dispose();
  }

  void _startWithMinutes(int minutes) {
    if (minutes <= 0 || widget.onStart == null) return;
    widget.onStart!(
      duration: Duration(minutes: minutes),
      title: _titleController.text.trim(),
      displayMode: _displayMode,
      soundEnabled: _soundEnabled,
    );
  }

  void _startCustom() {
    final parsed = int.tryParse(_customMinutesController.text.trim());
    if (parsed == null || parsed <= 0) return;
    _customMinutesController.clear();
    _startWithMinutes(parsed.clamp(1, 240));
  }

  @override
  Widget build(BuildContext context) {
    final timer = widget.timer;
    if (timer != null) {
      return _buildActiveTimer(context, timer);
    }
    return _buildIdleSetup(context);
  }

  Widget _buildIdleSetup(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _titleController,
          style: theme.textTheme.bodySmall,
          decoration: const InputDecoration(
            hintText: 'Título opcional (ex.: Intervalo)',
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final suggestion in const ['Exercício em dupla', 'Intervalo'])
              ActionChip(
                label: Text(suggestion, style: const TextStyle(fontSize: 11)),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onPressed: () {
                  _titleController.text = suggestion;
                },
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Iniciar rapidamente',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final minutes in const [2, 5, 10, 15])
              FilledButton.tonal(
                onPressed: widget.onStart == null
                    ? null
                    : () => _startWithMinutes(minutes),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  visualDensity: VisualDensity.compact,
                ),
                child: Text('$minutes min'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _customMinutesController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onSubmitted: (_) => _startCustom(),
                style: theme.textTheme.bodySmall,
                decoration: const InputDecoration(
                  hintText: 'Outro (min)',
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            OutlinedButton(
              onPressed: widget.onStart == null ? null : _startCustom,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                visualDensity: VisualDensity.compact,
              ),
              child: const Text('Iniciar'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Exibição no telão',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChip(
              label: const Text('Selo no canto'),
              selected: _displayMode == TimerDisplayMode.corner,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onSelected: (_) =>
                  setState(() => _displayMode = TimerDisplayMode.corner),
            ),
            ChoiceChip(
              label: const Text('Tela cheia'),
              selected: _displayMode == TimerDisplayMode.fullscreen,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onSelected: (_) =>
                  setState(() => _displayMode = TimerDisplayMode.fullscreen),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text('Som ao terminar', style: theme.textTheme.bodySmall),
            ),
            Switch(
              value: _soundEnabled,
              onChanged: (value) => setState(() => _soundEnabled = value),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildActiveTimer(BuildContext context, ActivityTimer timer) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final palette = AppPalette.of(context);
    final dark = theme.brightness == Brightness.dark;
    final isRunning = timer.status == TimerStatus.running;
    final isFinished = timer.status == TimerStatus.finished;

    final statusLabel = switch (timer.status) {
      TimerStatus.running => 'Em andamento',
      TimerStatus.paused => 'Pausado',
      TimerStatus.finished => 'Tempo encerrado',
    };
    final statusColor = switch (timer.status) {
      TimerStatus.running =>
        dark ? AppColors.connectedDark : AppColors.connected,
      TimerStatus.paused => dark ? AppColors.warningDark : AppColors.warning,
      TimerStatus.finished => AppColors.danger,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                timer.title.isNotEmpty ? timer.title : 'Temporizador',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                statusLabel,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: statusColor,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Semantics(
          liveRegion: true,
          label: 'Tempo restante ${timer.formattedRemaining()}, $statusLabel',
          child: Center(
            child: Text(
              timer.formattedRemaining(),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: isFinished ? AppColors.danger : colors.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: timer.progressAt(),
            minHeight: 6,
            backgroundColor: palette.border.withValues(alpha: 0.5),
            color: isFinished ? AppColors.danger : colors.primary,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (!isFinished)
              FilledButton.tonalIcon(
                onPressed: widget.onTogglePause,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  visualDensity: VisualDensity.compact,
                ),
                icon: Icon(
                  isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: 18,
                ),
                label: Text(isRunning ? 'Pausar' : 'Retomar'),
              ),
            OutlinedButton(
              onPressed: widget.onAddTime == null
                  ? null
                  : () => widget.onAddTime!(const Duration(minutes: 1)),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                visualDensity: VisualDensity.compact,
              ),
              child: const Text('+1 min'),
            ),
            OutlinedButton.icon(
              onPressed: widget.onSetDisplayMode == null
                  ? null
                  : () => widget.onSetDisplayMode!(
                      timer.displayMode == TimerDisplayMode.fullscreen
                          ? TimerDisplayMode.corner
                          : TimerDisplayMode.fullscreen,
                    ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                visualDensity: VisualDensity.compact,
              ),
              icon: Icon(
                timer.displayMode == TimerDisplayMode.fullscreen
                    ? Icons.picture_in_picture_alt_outlined
                    : Icons.fullscreen,
                size: 16,
              ),
              label: Text(
                timer.displayMode == TimerDisplayMode.fullscreen
                    ? 'Selo'
                    : 'Tela cheia',
              ),
            ),
            IconButton.outlined(
              tooltip: timer.soundEnabled
                  ? 'Desativar som ao terminar'
                  : 'Ativar som ao terminar',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              onPressed: widget.onSetSoundEnabled == null
                  ? null
                  : () => widget.onSetSoundEnabled!(!timer.soundEnabled),
              icon: Icon(
                timer.soundEnabled
                    ? Icons.volume_up_outlined
                    : Icons.volume_off_outlined,
                size: 18,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: widget.onClear,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 36),
            foregroundColor: AppColors.danger,
            visualDensity: VisualDensity.compact,
          ),
          icon: const Icon(Icons.stop_circle_outlined, size: 17),
          label: const Text('Encerrar'),
        ),
      ],
    );
  }
}

class QuickPollToolSection extends StatefulWidget {
  const QuickPollToolSection({
    super.key,
    required this.poll,
    this.connections = 0,
    this.pollHistory = const [],
    this.onStart,
    this.onToggleProjection,
    this.onToggleStudentResults,
    this.onClose,
    this.onReopen,
    this.onResetVotes,
    this.onRelaunch,
    this.onClearHistory,
    this.onClear,
  });

  final QuickPoll? poll;
  final int connections;
  final List<QuickPoll> pollHistory;
  final StartQuickPollCallback? onStart;
  final VoidCallback? onToggleProjection;
  final VoidCallback? onToggleStudentResults;
  final VoidCallback? onClose;
  final VoidCallback? onReopen;
  final VoidCallback? onResetVotes;
  final ValueChanged<QuickPoll>? onRelaunch;
  final VoidCallback? onClearHistory;
  final VoidCallback? onClear;

  @override
  State<QuickPollToolSection> createState() => _QuickPollToolSectionState();
}

class _QuickPollToolSectionState extends State<QuickPollToolSection> {
  final _questionController = TextEditingController();
  final List<TextEditingController> _optionControllers = [];
  PollPreset _selectedPreset = PollPreset.yesNo;
  bool _customized = false;
  bool _allowVoteChange = false;
  bool _showResultsToStudents = true;
  bool _showResultsOnProjection = false;

  @override
  void initState() {
    super.initState();
    _setOptionTexts(PollPreset.yesNo.options);
  }

  void _setOptionTexts(List<String> options) {
    for (final controller in _optionControllers) {
      controller.dispose();
    }
    _optionControllers
      ..clear()
      ..addAll([for (final text in options) TextEditingController(text: text)]);
  }

  void _applyPreset(PollPreset preset) {
    _questionController.text = preset.defaultQuestion;
    _setOptionTexts(preset.options);
    setState(() {
      _selectedPreset = preset;
      _customized = false;
    });
  }

  void _addOption() {
    if (_optionControllers.length >= 8) return;
    setState(() {
      _optionControllers.add(TextEditingController());
      _customized = true;
    });
  }

  void _removeOption(int index) {
    if (_optionControllers.length <= 2) return;
    final removed = _optionControllers.removeAt(index);
    removed.dispose();
    setState(() => _customized = true);
  }

  List<String> get _cleanedOptions => [
    for (final controller in _optionControllers)
      if (controller.text.trim().isNotEmpty) controller.text.trim(),
  ];

  bool get _canStart => widget.onStart != null && _cleanedOptions.length >= 2;

  @override
  void dispose() {
    _questionController.dispose();
    for (final controller in _optionControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _submitPoll() {
    final options = _cleanedOptions;
    if (widget.onStart == null || options.length < 2) return;
    final matchesPreset =
        !_customized &&
        options.length == _selectedPreset.options.length &&
        [
          for (var i = 0; i < options.length; i++)
            options[i] == _selectedPreset.options[i],
        ].every((same) => same);
    widget.onStart!(
      matchesPreset ? _selectedPreset : PollPreset.custom,
      question: _questionController.text.trim(),
      customOptions: options,
      allowVoteChange: _allowVoteChange,
      showResultsToStudents: _showResultsToStudents,
      showResultsOnProjection: _showResultsOnProjection,
    );
    _questionController.clear();
    _setOptionTexts(PollPreset.yesNo.options);
    setState(() {
      _selectedPreset = PollPreset.yesNo;
      _customized = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final poll = widget.poll;
    if (poll != null) {
      return _buildActivePoll(context, poll);
    }
    return _buildIdleSetup(context);
  }

  Widget _buildIdleSetup(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Modelos rápidos',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final preset in const [
              PollPreset.yesNo,
              PollPreset.abcd,
              PollPreset.pulse,
            ])
              ActionChip(
                label: Text(preset.label, style: const TextStyle(fontSize: 12)),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onPressed: () => _applyPreset(preset),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _questionController,
          style: theme.textTheme.bodySmall,
          decoration: const InputDecoration(
            labelText: 'Pergunta',
            hintText: 'Ex.: Qual alternativa está correta?',
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Opções (2 a 8)',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 6),
        for (var i = 0; i < _optionControllers.length; i++) ...[
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _optionControllers[i],
                  onChanged: (_) => setState(() => _customized = true),
                  style: theme.textTheme.bodySmall,
                  decoration: InputDecoration(
                    labelText: 'Opção ${i + 1}',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 9,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Remover opção',
                visualDensity: VisualDensity.compact,
                onPressed: _optionControllers.length > 2
                    ? () => _removeOption(i)
                    : null,
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
          if (i + 1 < _optionControllers.length) const SizedBox(height: 6),
        ],
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _optionControllers.length < 8 ? _addOption : null,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            ),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('+ Adicionar opção'),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Configurações',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: palette.muted,
          ),
        ),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Permitir que alunos troquem o voto'),
          value: _allowVoteChange,
          onChanged: (value) => setState(() => _allowVoteChange = value),
        ),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Mostrar resultados aos alunos'),
          value: _showResultsToStudents,
          onChanged: (value) => setState(() => _showResultsToStudents = value),
        ),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Projetar resultados no telão ao iniciar'),
          value: _showResultsOnProjection,
          onChanged: (value) =>
              setState(() => _showResultsOnProjection = value),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: _canStart ? _submitPoll : null,
          icon: const Icon(Icons.play_arrow_rounded, size: 18),
          label: const Text('Iniciar enquete'),
        ),
        if (widget.pollHistory.isNotEmpty) ...[
          const SizedBox(height: 16),
          _PollHistoryList(
            history: widget.pollHistory,
            onRelaunch: widget.onRelaunch,
            onClear: widget.onClearHistory,
          ),
        ],
      ],
    );
  }

  Widget _buildActivePoll(BuildContext context, QuickPoll poll) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final palette = AppPalette.of(context);
    final dark = theme.brightness == Brightness.dark;
    final total = poll.totalVotes;
    final maxCount = poll.counts.fold(0, (a, b) => a > b ? a : b);
    final participationPct = widget.connections > 0 && total > 0
        ? ((total / widget.connections) * 100).round().clamp(0, 100)
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                poll.question,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color:
                    (poll.isOpen
                            ? (dark
                                  ? AppColors.connectedDark
                                  : AppColors.connected)
                            : palette.muted)
                        .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                poll.isOpen ? 'Aberta' : 'Encerrada',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: poll.isOpen
                      ? (dark ? AppColors.connectedDark : AppColors.connected)
                      : palette.muted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                participationPct != null
                    ? '$total ${total == 1 ? 'voto' : 'votos'} · $participationPct% da turma'
                    : '$total ${total == 1 ? 'voto' : 'votos'}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.muted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            if (poll.allowVoteChange)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Troca de voto liberada',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: colors.primary,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < poll.options.length; i++) ...[
          _PollResultRow(
            key: ValueKey((poll.id, i)),
            label: poll.options[i],
            count: poll.counts[i],
            fraction: poll.fractionFor(i),
            leading: maxCount > 0 && poll.counts[i] == maxCount,
          ),
          if (i + 1 < poll.options.length) const SizedBox(height: 8),
        ],
        const SizedBox(height: 12),
        if (poll.showResultsOnProjection)
          FilledButton.icon(
            onPressed: widget.onToggleProjection,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            icon: const Icon(Icons.cast_connected, size: 17),
            label: const Text('Projetar no telão'),
          )
        else
          OutlinedButton.icon(
            onPressed: widget.onToggleProjection,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              foregroundColor: colors.primary,
              side: BorderSide(color: colors.primary),
            ),
            icon: const Icon(Icons.cast, size: 17),
            label: const Text('Projetar no telão'),
          ),
        if (widget.onToggleStudentResults != null) ...[
          const SizedBox(height: 6),
          if (poll.showResultsToStudents)
            FilledButton.tonalIcon(
              onPressed: widget.onToggleStudentResults,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              icon: const Icon(Icons.visibility_outlined, size: 17),
              label: const Text('Mostrar resultados aos alunos'),
            )
          else
            OutlinedButton.icon(
              onPressed: widget.onToggleStudentResults,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              icon: const Icon(Icons.visibility_off_outlined, size: 17),
              label: const Text('Mostrar resultados aos alunos'),
            ),
        ],
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          alignment: WrapAlignment.spaceBetween,
          children: [
            if (poll.isOpen)
              TextButton(
                onPressed: widget.onClose,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('Encerrar votação'),
              )
            else if (widget.onReopen != null)
              TextButton(
                onPressed: widget.onReopen,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('Reabrir votação'),
              ),
            if (widget.onResetVotes != null && total > 0)
              TextButton(
                onPressed: widget.onResetVotes,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('Zerar votos'),
              ),
            TextButton(
              onPressed: widget.onClear,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                visualDensity: VisualDensity.compact,
                foregroundColor: AppColors.danger,
              ),
              child: const Text('Fechar'),
            ),
          ],
        ),
      ],
    );
  }
}

class _PollHistoryList extends StatelessWidget {
  const _PollHistoryList({
    required this.history,
    this.onRelaunch,
    this.onClear,
  });

  final List<QuickPoll> history;
  final ValueChanged<QuickPoll>? onRelaunch;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final palette = AppPalette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Enquetes anteriores (${history.length})',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: palette.muted,
                ),
              ),
            ),
            if (onClear != null)
              TextButton(
                onPressed: onClear,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 28),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('Limpar', style: TextStyle(fontSize: 11.5)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (var i = 0; i < history.length && i < 5; i++) ...[
          if (i > 0) const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border.withValues(alpha: 0.7)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        history[i].question,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${history[i].totalVotes} ${history[i].totalVotes == 1 ? 'voto' : 'votos'} · ${history[i].options.join(' / ')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: palette.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (onRelaunch != null) ...[
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => onRelaunch!(history[i]),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 30),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      visualDensity: VisualDensity.compact,
                      foregroundColor: colors.primary,
                    ),
                    child: const Text(
                      'Repetir',
                      style: TextStyle(fontSize: 11.5),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _PollResultRow extends StatelessWidget {
  const _PollResultRow({
    super.key,
    required this.label,
    required this.count,
    required this.fraction,
    this.leading = false,
  });

  final String label;
  final int count;
  final double fraction;
  final bool leading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final palette = AppPalette.of(context);
    final pct = (fraction * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: leading ? FontWeight.w700 : FontWeight.w600,
                  color: leading ? colors.primary : null,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$count ($pct%)',
              style: theme.textTheme.bodySmall?.copyWith(
                color: leading ? colors.primary : palette.muted,
                fontWeight: leading ? FontWeight.w700 : null,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: PollResultAnimation(
            fraction: fraction,
            builder: (context, value, _) => LinearProgressIndicator(
              value: value,
              semanticsValue: '$pct%',
              minHeight: leading ? 8 : 7,
              color: leading
                  ? colors.primary
                  : colors.primary.withValues(alpha: 0.6),
              backgroundColor: palette.border.withValues(alpha: 0.5),
            ),
          ),
        ),
      ],
    );
  }
}

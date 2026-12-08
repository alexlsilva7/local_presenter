import 'dart:async';

import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/ui/app_theme.dart';
import '../../domain/entities/presentation.dart';
import '../../domain/entities/slide_annotation.dart';
import 'widgets/annotation_toolbar.dart';
import 'widgets/classroom_interaction_dialog.dart';
import 'widgets/go_to_slide_dialog.dart';
import 'widgets/presenter_annotation_surface.dart';
import 'presenter_view_model.dart';
import 'widgets/import_panel.dart';
import 'widgets/laser_settings_dialog.dart';
import 'widgets/lesson_stopwatch.dart';
import 'widgets/lesson_export.dart';
import 'widgets/remote_control_dialog.dart';
import 'widgets/shortcuts_dialog.dart';
import 'widgets/whiteboard_page_strip.dart';
import 'widgets/live_panel.dart';
import '../widgets/whiteboard.dart';
import 'widgets/presenter_settings_dialog.dart';
import 'widgets/pptx_compatibility_panel.dart';
import 'widgets/presenter_header.dart';
import 'widgets/presenter_invitation.dart';
import 'widgets/projection_controls.dart';
import 'widgets/sharing_panel.dart';

class PresenterView extends StatefulWidget {
  const PresenterView({
    super.key,
    required this.viewModel,
    this.initialPaths = const [],
  });

  final PresenterViewModel viewModel;
  final List<String> initialPaths;

  @override
  State<PresenterView> createState() => _PresenterViewState();
}

class _PresenterViewState extends State<PresenterView> {
  PresenterViewModel get vm => widget.viewModel;
  bool _annotationPaletteOpen = false;
  bool _editingText = false;
  final _invitationMenu = MenuController();
  final _invitationKey = GlobalKey();
  final _stopwatchKey = GlobalKey();
  bool _exportingLesson = false;

  Future<bool> _confirmReplace() async {
    if (!mounted) return false;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Trocar de arquivo?'),
            content: const Text(
              'Ao abrir o novo arquivo, as anotações e as páginas do quadro desta aula serão descartadas.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Trocar arquivo'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _exportLesson() async {
    if (_exportingLesson) return;
    final pages = vm.lessonExportPages().toList();
    if (pages.isEmpty) return;
    setState(() => _exportingLesson = true);
    Directory? output;
    var completed = 0;
    try {
      final path = await getDirectoryPath(confirmButtonText: 'Exportar aqui');
      if (path == null || !mounted) return;
      output = await Directory(path).createTemp('Apresentaqui-');
      for (final (index, page) in pages.indexed) {
        await exportLessonPage(
          output,
          name: '${(index + 1).toString().padLeft(4, '0')} - ${page.name}',
          frame: page.frame,
          background: page.background,
          placement: page.placement,
          marks: page.marks,
        );
        completed++;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Aula exportada para ${output.path}')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              output == null
                  ? 'Não foi possível abrir a pasta de exportação.'
                  : 'Exportação interrompida após $completed de ${pages.length} páginas. ${output.path}',
            ),
          ),
        );
      }
      debugPrint('Falha ao exportar a aula: $error');
    } finally {
      if (mounted) setState(() => _exportingLesson = false);
    }
  }

  Future<void> _goToSlide() async {
    final deck = vm.presentation;
    if (deck == null || deck.slides.isEmpty || vm.snapshot.isWhiteboard) return;
    vm.clearLaser();
    final index = await showDialog<int>(
      context: context,
      builder: (context) => GoToSlideDialog(slideCount: deck.slides.length),
    );
    if (index != null &&
        mounted &&
        vm.panel == PresenterPanel.live &&
        identical(vm.presentation, deck)) {
      vm.selectSlide(index);
    }
  }

  Future<void> _togglePanelInvitation() async {
    if (_invitationMenu.isOpen) {
      _invitationMenu.close();
      return;
    }
    final anchor = _invitationKey.currentContext;
    if (anchor == null) return;
    await Scrollable.ensureVisible(
      anchor,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    );
    if (!anchor.mounted) return;
    await Scrollable.ensureVisible(
      anchor,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    );
    if (anchor.mounted && vm.isSharing && vm.url != null) {
      _invitationMenu.open();
    }
  }

  void _toggleAnnotationPalette() {
    setState(() => _annotationPaletteOpen = !_annotationPaletteOpen);
    if (!_annotationPaletteOpen) vm.selectAnnotationTool(AnnotationTool.cursor);
  }

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocusChanged);
    vm.initialize(initialPaths: widget.initialPaths);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocusChanged);
    super.dispose();
  }

  void _onFocusChanged() {
    final editing = _hasEditableFocus();
    if (editing != _editingText && mounted) {
      setState(() => _editingText = editing);
    }
  }

  bool _hasEditableFocus() {
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext == null) return false;
    return focusContext.widget is EditableText ||
        focusContext.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  Future<void> _confirmEnd({bool stop = false}) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          stop ? 'Parar o compartilhamento?' : 'Encerrar a apresentação?',
        ),
        content: Text(
          stop
              ? 'O site ficará indisponível para os alunos.'
              : vm.isSharing
              ? 'Os alunos verão a mensagem de encerramento.'
              : 'Você voltará aos arquivos recentes.',
        ),
        actions: [
          if (!stop)
            TextButton.icon(
              onPressed: () {
                Navigator.pop(context, false);
                _exportLesson();
              },
              icon: const Icon(Icons.download_outlined),
              label: const Text('Exportar aula em PNG'),
            ),
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Continuar aula'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              stop ? 'Parar compartilhamento' : 'Encerrar apresentação',
            ),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    if (stop) {
      await vm.stopSharing();
    } else {
      vm.end();
    }
  }

  Future<void> _remote() async {
    if (vm.remoteUrl == null) await vm.enableRemote();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => ListenableBuilder(
        listenable: vm,
        builder: (context, _) => RemoteControlDialog(
          remoteUrl: vm.remoteUrl,
          onRegenerateToken: vm.regenerateRemoteToken,
          onDisableRemote: vm.disableRemote,
        ),
      ),
    );
  }

  void _network() => _settings(SettingsSection.network);

  void _projection() => showDialog<void>(
    context: context,
    builder: (context) => ListenableBuilder(
      listenable: vm,
      builder: (context, _) => ProjectionControls(
        monitors: vm.monitors,
        selectedId: vm.selectedMonitorId,
        open: vm.projectionOpen,
        busy: vm.projectionBusy,
        warning: vm.projectionWarning,
        onSelect: vm.selectMonitor,
        onOpen: vm.openProjection,
        onClose: vm.closeProjection,
        onRefresh: vm.refreshMonitors,
      ),
    ),
  );

  void _laserSettings() {
    vm.clearLaser();
    showDialog<void>(
      context: context,
      builder: (context) => LaserSettingsDialog(
        settings: vm.laserSettings,
        onSave: vm.saveLaserSettings,
      ),
    );
  }

  void _settings([SettingsSection section = SettingsSection.appearance]) {
    vm.clearLaser();
    showDialog<void>(
      context: context,
      builder: (context) => PresenterSettingsDialog(
        viewModel: vm,
        initialSection: section,
        onStopSharing: () => _confirmEnd(stop: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: vm,
    builder: (context, _) {
      final live = vm.panel == PresenterPanel.live && vm.presentation != null;
      final sharing = vm.panel == PresenterPanel.sharing;
      final local = vm.snapshot.status == PresentationStatus.local;
      final presenting = (live || sharing) && vm.snapshot.status.isActive;
      final replacing = presenting && vm.busy;
      final stopwatch = LessonStopwatch(
        key: _stopwatchKey,
        clock: vm.lessonClock,
      );
      final laserKeyId = vm.laserShortcut.keyId;
      final hasNotices =
          replacing ||
          vm.error != null ||
          vm.warning != null ||
          vm.compatibilityIssues.isNotEmpty;

      final hasSlides = vm.presentation?.slides.isNotEmpty ?? false;
      final currentFrame = vm.snapshot.currentFrame;

      return CallbackShortcuts(
        bindings: _editingText
            ? const {}
            : {
                if (live &&
                    presenting &&
                    hasSlides &&
                    !vm.snapshot.isWhiteboard)
                  GoToSlideDialog.shortcut: _goToSlide,
                if (presenting) ...{
                  const SingleActivator(LogicalKeyboardKey.arrowRight): vm.next,
                  const SingleActivator(LogicalKeyboardKey.pageDown): vm.next,
                  const SingleActivator(LogicalKeyboardKey.arrowLeft):
                      vm.previous,
                  const SingleActivator(LogicalKeyboardKey.pageUp): vm.previous,
                  const SingleActivator(
                    LogicalKeyboardKey.keyB,
                    includeRepeats: false,
                  ): vm.toggleBlack,
                },
                if (sharing || (live && vm.isSharing && vm.url != null))
                  const SingleActivator(
                    LogicalKeyboardKey.keyQ,
                    includeRepeats: false,
                  ): sharing
                      ? vm.closeSharingPanel
                      : _togglePanelInvitation,
                if (vm.canProjectInvitation)
                  const SingleActivator(
                    LogicalKeyboardKey.keyQ,
                    shift: true,
                    includeRepeats: false,
                  ): vm.toggleProjectionInvitation,
                if (sharing)
                  const SingleActivator(LogicalKeyboardKey.escape):
                      vm.closeSharingPanel,
                if (vm.panel == PresenterPanel.reorder)
                  const SingleActivator(LogicalKeyboardKey.escape):
                      vm.closeReorder,
                if (vm.canAnnotate) ...{
                  if (vm.canToggleWhiteboard)
                    const SingleActivator(
                      LogicalKeyboardKey.keyW,
                      includeRepeats: false,
                    ): vm.toggleWhiteboard,
                  if (vm.selectedAnnotation != null)
                    for (final key in [
                      LogicalKeyboardKey.delete,
                      LogicalKeyboardKey.backspace,
                    ])
                      SingleActivator(key, includeRepeats: false):
                          vm.deleteSelectedAnnotation,
                  for (final tool in AnnotationTool.values)
                    SingleActivator(
                      LogicalKeyboardKey(tool.keyId),
                      includeRepeats: false,
                    ): () {
                      setState(() => _annotationPaletteOpen = true);
                      vm.selectAnnotationTool(tool);
                    },
                  const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
                      vm.undoAnnotation,
                  const SingleActivator(
                    LogicalKeyboardKey.keyZ,
                    control: true,
                    shift: true,
                  ): vm.redoAnnotation,
                  const SingleActivator(LogicalKeyboardKey.keyY, control: true):
                      vm.redoAnnotation,
                  if (vm.annotationTool != AnnotationTool.cursor ||
                      vm.selectedAnnotation != null)
                    const SingleActivator(LogicalKeyboardKey.escape):
                        vm.leaveAnnotationTool,
                },
                if (vm.canUseLaser && laserKeyId != null)
                  SingleActivator(
                    LogicalKeyboardKey(laserKeyId),
                    includeRepeats: false,
                  ): vm.toggleLaser,
                if (vm.canUseLaser)
                  const SingleActivator(
                    LogicalKeyboardKey.keyS,
                    includeRepeats: false,
                  ): vm.toggleSpotlight,
              },
        child: Focus(
          autofocus: true,
          onKeyEvent: (node, event) {
            if (vm.canAnnotate &&
                event is KeyDownEvent &&
                event.logicalKey == LogicalKeyboardKey.keyV &&
                HardwareKeyboard.instance.isControlPressed &&
                !HardwareKeyboard.instance.isAltPressed &&
                !HardwareKeyboard.instance.isMetaPressed &&
                !_hasEditableFocus()) {
              unawaited(vm.pasteClipboardImage());
              return KeyEventResult.handled;
            }
            if (presenting &&
                node.hasPrimaryFocus &&
                event is KeyDownEvent &&
                event.logicalKey == LogicalKeyboardKey.space) {
              vm.next();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: Scaffold(
            body: SafeArea(
              child: LayoutBuilder(
                builder: (context, bounds) => Column(
                  children: [
                    PresenterHeader(
                      title: presenting ? vm.presentation?.title : null,
                      onEnd:
                          presenting &&
                              !vm.busy &&
                              !vm.changingSharing &&
                              !_exportingLesson
                          ? _confirmEnd
                          : null,
                      showChoose: presenting,
                      localActions: live && local,
                      showReorder: !vm.isWhiteboardOnly && hasSlides,
                      starting: vm.starting,
                      onChoose: vm.canChooseFiles && !_exportingLesson
                          ? () =>
                                vm.chooseFiles(confirmReplace: _confirmReplace)
                          : null,
                      onReorder:
                          live &&
                              local &&
                              !vm.busy &&
                              !vm.changingSharing &&
                              !vm.isWhiteboardOnly &&
                              hasSlides
                          ? vm.openReorder
                          : null,
                      onShare: live && local && !vm.busy && !vm.changingSharing
                          ? vm.openForAudience
                          : null,
                      onShortcuts: () => showDialog<void>(
                        context: context,
                        builder: (context) =>
                            ShortcutsDialog(laserShortcut: vm.laserShortcut),
                      ),
                      projectionOpen: vm.projectionOpen,
                      projectionWarning: vm.projectionWarning,
                      onSettings: _settings,
                      onRemote: sharing && presenting ? _remote : null,
                      onProjection: _projection,
                      onLaserSettings: !live && !sharing
                          ? _laserSettings
                          : null,
                    ),
                    if (hasNotices)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: bounds.maxHeight * .33,
                        ),
                        child: SingleChildScrollView(
                          primary: false,
                          child: Column(
                            children: [
                              if (replacing)
                                MaterialBanner(
                                  content: _ElapsedBannerText(
                                    progress: vm.progress,
                                  ),
                                  leading: SizedBox.square(
                                    dimension: 24,
                                    child: CircularProgressIndicator(
                                      value: vm.progress.fraction,
                                      semanticsLabel:
                                          'Progresso da troca de arquivo',
                                    ),
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: vm.cancel,
                                      child: const Text('Cancelar'),
                                    ),
                                  ],
                                ),
                              if (vm.error != null)
                                MaterialBanner(
                                  content: Text(vm.error!),
                                  leading: const Icon(Icons.error_outline),
                                  actions: [
                                    TextButton(
                                      onPressed: vm.clearError,
                                      child: const Text('Fechar'),
                                    ),
                                  ],
                                ),
                              if (vm.compatibilityIssues.isNotEmpty)
                                PptxCompatibilityPanel(
                                  issues: vm.compatibilityIssues,
                                  onStatic: vm.importStaticVersion,
                                  onCancel: vm.dismissCompatibility,
                                ),
                              if (vm.importNotice case final notice?)
                                MaterialBanner(
                                  content: Text(notice),
                                  leading: const Icon(Icons.info_outline),
                                  actions: [
                                    TextButton(
                                      onPressed: vm.dismissImportNotice,
                                      child: const Text('Fechar'),
                                    ),
                                  ],
                                ),
                              if (vm.warning != null)
                                MaterialBanner(
                                  content: Text(vm.warning!),
                                  leading: const Icon(Icons.wifi_off_outlined),
                                  actions: [
                                    TextButton(
                                      onPressed: _network,
                                      child: const Text('Ver redes'),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                    Expanded(
                      child: sharing
                          ? SharingPanel(
                              url: vm.url,
                              title: vm.presentation?.title ?? '',
                              connections: vm.connections,
                              onBack: vm.closeSharingPanel,
                              onNetwork: _network,
                              onOpenWindow: vm.canOpenInvitationWindow
                                  ? vm.openInvitationWindow
                                  : null,
                              onProjectionInvitation: vm.canProjectInvitation
                                  ? vm.toggleProjectionInvitation
                                  : null,
                              projectionInvitationVisible:
                                  vm.projectionInvitationVisible,
                              projectionInvitationMode:
                                  vm.projectionInvitationMode,
                              onProjectionInvitationMode:
                                  vm.canProjectInvitation
                                  ? vm.setProjectionInvitationMode
                                  : null,
                              projectionOpen: vm.projectionOpen,
                            )
                          : live
                          ? LivePanel(
                              snapshot: vm.snapshot,
                              isSharing: vm.isSharing,
                              connections: vm.connections,
                              navigation: vm.snapshot.navigation,
                              onRemote: _remote,
                              onAudienceSettings: () =>
                                  _settings(SettingsSection.audience),
                              onShare:
                                  live &&
                                      local &&
                                      !vm.busy &&
                                      !vm.changingSharing
                                  ? vm.openForAudience
                                  : null,
                              starting: vm.starting,
                              projectionInvitationMode:
                                  vm.projectionInvitationMode,
                              onProjectionInvitationMode:
                                  vm.canProjectInvitation
                                  ? vm.setProjectionInvitationMode
                                  : null,
                              projectionOpen: vm.projectionOpen,
                              stopwatch: stopwatch,
                              invitation: vm.isSharing
                                  ? PresenterInvitation(
                                      key: _invitationKey,
                                      url: vm.url,
                                      menu: _invitationMenu,
                                      onOpenWindow: vm.canOpenInvitationWindow
                                          ? vm.openInvitationWindow
                                          : null,
                                      onProjectionInvitation:
                                          vm.canProjectInvitation
                                          ? vm.toggleProjectionInvitation
                                          : null,
                                      projectionInvitationVisible:
                                          vm.projectionInvitationVisible,
                                      projectionInvitationMode:
                                          vm.projectionInvitationMode,
                                      onProjectionInvitationMode:
                                          vm.canProjectInvitation
                                          ? vm.setProjectionInvitationMode
                                          : null,
                                      projectionOpen: vm.projectionOpen,
                                    )
                                  : null,
                              annotationPaletteOpen:
                                  vm.snapshot.isWhiteboard ||
                                  _annotationPaletteOpen,
                              onWhiteboard: vm.canToggleWhiteboard
                                  ? vm.toggleWhiteboard
                                  : null,
                              onToggleAnnotationPalette:
                                  _toggleAnnotationPalette,
                              annotationToolbar: AnnotationToolbar(
                                viewModel: vm,
                              ),
                              annotationColorRail: AnnotationColorRail(
                                viewModel: vm,
                              ),
                              whiteboardPageStrip: WhiteboardPageStrip(
                                viewModel: vm,
                              ),
                              whiteboardCursorMode:
                                  vm.annotationTool == AnnotationTool.cursor &&
                                  !vm.laserEnabled &&
                                  !vm.spotlightEnabled,
                              onSelectCursorTool: vm.canAnnotate
                                  ? () => vm.selectAnnotationTool(
                                      AnnotationTool.cursor,
                                    )
                                  : null,
                              annotationSurface: (child) =>
                                  PresenterAnnotationSurface(
                                    viewModel: vm,
                                    revision: vm.snapshot.revision,
                                    tool: vm.annotationTool,
                                    slideSize:
                                        vm.snapshot.isWhiteboard ||
                                            currentFrame == null
                                        ? whiteboardSize
                                        : Size(
                                            currentFrame.width.toDouble(),
                                            currentFrame.height.toDouble(),
                                          ),
                                    child: child,
                                  ),
                              laser: vm.laser,
                              laserEnabled: vm.laserEnabled,
                              spotlightEnabled: vm.spotlightEnabled,
                              laserShortcut: vm.laserShortcut,
                              onLaserPoint: vm.moveLaser,
                              onLaserToggle: vm.toggleLaser,
                              onSpotlightToggle: vm.toggleSpotlight,
                              onLaserSettings: _laserSettings,
                              onSelect: vm.selectSlide,
                              onGoToSlide:
                                  vm.snapshot.isWhiteboard || !hasSlides
                                  ? null
                                  : _goToSlide,
                              onPrevious: vm.previous,
                              onNext: vm.next,
                              onBlack: vm.toggleBlack,
                              classroom: vm.classroom,
                              classroomListenable: vm,
                              readClassroom: () => vm.classroom,
                              readConnections: () => vm.connections,
                              interactionAlert: vm.interactionAlert,
                              interactionSoundEnabled:
                                  vm.interactionSoundEnabled,
                              readInteractionSoundEnabled: () =>
                                  vm.interactionSoundEnabled,
                              onDismissInteractionAlert:
                                  vm.dismissInteractionAlert,
                              classroomActions: ClassroomInteractionActions(
                                onSendSnippet: vm.sendSnippet,
                                onRemoveSnippet: vm.removeSnippet,
                                onClearSnippets: vm.clearSnippets,
                                onStartActivityTimer: vm.startActivityTimer,
                                onToggleActivityTimerPause:
                                    vm.toggleActivityTimerPause,
                                onAddActivityTimerTime: vm.addActivityTimerTime,
                                onSetActivityTimerDisplayMode:
                                    vm.setActivityTimerDisplayMode,
                                onSetActivityTimerSoundEnabled:
                                    vm.setActivityTimerSoundEnabled,
                                onClearActivityTimer: vm.clearActivityTimer,
                                onStartQuickPoll: vm.startQuickPoll,
                                onTogglePollProjection: vm.togglePollProjection,
                                onTogglePollStudentResults:
                                    vm.togglePollShowResultsToStudents,
                                onCloseQuickPoll: vm.closeQuickPoll,
                                onReopenQuickPoll: vm.reopenQuickPoll,
                                onResetQuickPollVotes: vm.resetQuickPollVotes,
                                onRelaunchQuickPoll: vm.relaunchQuickPoll,
                                onClearPollHistory: vm.clearPollHistory,
                                onClearQuickPoll: vm.clearQuickPoll,
                                onSetQuestionsEnabled: vm.setQuestionsEnabled,
                                onToggleQuestionAnswered:
                                    vm.toggleQuestionAnswered,
                                onToggleQuestionProjected:
                                    vm.toggleQuestionProjected,
                                onClearProjectedQuestion:
                                    vm.clearProjectedQuestion,
                                onRemoveQuestion: vm.removeQuestion,
                                onClearAnsweredQuestions:
                                    vm.clearAnsweredQuestions,
                                onClearQuestions: vm.clearQuestions,
                                onSetHandsEnabled: vm.setHandsEnabled,
                                onToggleHandCalled: vm.toggleHandCalled,
                                onLowerHand: vm.lowerHand,
                                onLowerAllHands: vm.lowerAllHands,
                                onJumpToSlide: vm.selectSlide,
                                onToggleInteractionSound:
                                    vm.toggleInteractionSound,
                              ),
                              onSendSnippet: vm.sendSnippet,
                              onRemoveSnippet: vm.removeSnippet,
                              onClearSnippets: vm.clearSnippets,
                              onStartActivityTimer: vm.startActivityTimer,
                              onToggleActivityTimerPause:
                                  vm.toggleActivityTimerPause,
                              onAddActivityTimerTime: vm.addActivityTimerTime,
                              onSetActivityTimerDisplayMode:
                                  vm.setActivityTimerDisplayMode,
                              onSetActivityTimerSoundEnabled:
                                  vm.setActivityTimerSoundEnabled,
                              onClearActivityTimer: vm.clearActivityTimer,
                              onStartQuickPoll: vm.startQuickPoll,
                              onTogglePollProjection: vm.togglePollProjection,
                              onTogglePollStudentResults:
                                  vm.togglePollShowResultsToStudents,
                              onCloseQuickPoll: vm.closeQuickPoll,
                              onClearQuickPoll: vm.clearQuickPoll,
                              onRemoveSlide: vm.removeSlide,
                            )
                          : vm.panel == PresenterPanel.reorder
                          ? ReorderPanel(
                              deck: vm.presentation!,
                              onBack: vm.closeReorder,
                              onReorder: vm.reorder,
                              onToggleHidden: vm.toggleSlideHidden,
                              onInsertBlank: vm.insertBlankSlide,
                              onRemoveSlide: vm.removeSlide,
                            )
                          : ImportPanel(
                              recents: vm.recents,
                              busy: vm.busy,
                              progress: vm.progress,
                              ended:
                                  vm.snapshot.status ==
                                  PresentationStatus.ended,
                              serverRunning: vm.showsAudienceEnding,
                              onStopSharing: () => _confirmEnd(stop: true),
                              onClearRecents: vm.clearRecents,
                              onChoose: vm.chooseFiles,
                              onDemo: vm.demo,
                              onOpenWhiteboard: vm.openWhiteboard,
                              onPaths: vm.importPaths,
                              onCancel: vm.cancel,
                              onOpenRecent: vm.openRecent,
                              onRemoveRecent: vm.removeRecent,
                            ),
                    ),
                    if (!live && vm.snapshot.status.isActive)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: stopwatch,
                        ),
                      ),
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

class _ElapsedBannerText extends StatefulWidget {
  const _ElapsedBannerText({required this.progress});

  final ImportProgress progress;

  @override
  State<_ElapsedBannerText> createState() => _ElapsedBannerTextState();
}

class _ElapsedBannerTextState extends State<_ElapsedBannerText> {
  Timer? _timer;
  DateTime? _startedAt;
  Duration _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(_ElapsedBannerText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.progress.showElapsed != widget.progress.showElapsed) {
      _syncTimer();
    }
  }

  void _syncTimer() {
    if (widget.progress.showElapsed) {
      _startedAt ??= DateTime.now();
      _elapsed = DateTime.now().difference(_startedAt!);
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _startedAt == null) return;
        setState(() => _elapsed = DateTime.now().difference(_startedAt!));
      });
    } else {
      _timer?.cancel();
      _timer = null;
      _startedAt = null;
      _elapsed = Duration.zero;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final detail = widget.progress.detail;
    final minutes = (_elapsed.inSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_elapsed.inSeconds % 60).toString().padLeft(2, '0');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${widget.progress.stage}…'),
        if (detail != null && detail.isNotEmpty)
          Text(detail, style: Theme.of(context).textTheme.bodySmall),
        if (widget.progress.showElapsed)
          Text(
            'Tempo decorrido: $minutes:$seconds',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
      ],
    );
  }
}

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../../../domain/entities/audience_navigation.dart';
import '../../../domain/entities/classroom_tools.dart';
import '../../../domain/entities/laser.dart';
import '../../widgets/laser_overlay.dart';
import '../../../domain/entities/presentation.dart';
import '../../../domain/entities/projection.dart';
import '../../widgets/brand.dart';
import '../../widgets/whiteboard.dart';
import '../presenter_view_model.dart'
    show ClassroomAlertKind, ClassroomInteractionAlert;
import 'classroom_interaction_dialog.dart';
import 'classroom_tools_panel.dart';
import 'go_to_slide_dialog.dart';
import 'laser_settings_dialog.dart' show laserShortcutLabel;
import 'lesson_stopwatch.dart';
import 'live_lesson_panel.dart' show LessonAudienceStatus;
import 'presenter_laser_input.dart';
import 'slide_preview.dart';
import 'slide_step_indicator.dart';

enum _RightSidebarTab { lesson, interaction }

class LivePanel extends StatefulWidget {
  const LivePanel({
    super.key,
    required this.snapshot,
    this.sharing,
    this.isSharing,
    this.connections = 0,
    this.navigation,
    this.onRemote,
    this.onAudienceSettings,
    this.stopwatch,
    this.invitation,
    required this.annotationToolbar,
    required this.annotationPaletteOpen,
    required this.onToggleAnnotationPalette,
    required this.annotationSurface,
    required this.laser,
    required this.laserEnabled,
    required this.laserShortcut,
    required this.onLaserPoint,
    required this.onLaserToggle,
    required this.onLaserSettings,
    required this.onSelect,
    this.onGoToSlide,
    required this.onPrevious,
    required this.onNext,
    required this.onBlack,
    required this.onWhiteboard,
    this.onShare,
    this.starting = false,
    this.projectionInvitationMode = ProjectionInvitationMode.off,
    this.onProjectionInvitationMode,
    this.projectionOpen = false,
    this.spotlightEnabled = false,
    this.onSpotlightToggle,
    this.classroom = ClassroomSnapshot.empty,
    this.classroomListenable,
    this.readClassroom,
    this.readConnections,
    this.classroomActions,
    this.interactionAlert,
    this.interactionSoundEnabled = true,
    this.readInteractionSoundEnabled,
    this.onDismissInteractionAlert,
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
    this.onRemoveSlide,
    this.annotationColorRail,
    this.whiteboardPageStrip,
    this.whiteboardCursorMode = false,
    this.onSelectCursorTool,
  });

  final PresentationSnapshot snapshot;
  final ClassroomSnapshot classroom;
  final Listenable? classroomListenable;
  final ClassroomSnapshot Function()? readClassroom;
  final int Function()? readConnections;
  final ClassroomInteractionActions? classroomActions;
  final ClassroomInteractionAlert? interactionAlert;
  final bool interactionSoundEnabled;
  final bool Function()? readInteractionSoundEnabled;
  final VoidCallback? onDismissInteractionAlert;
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
  final ValueChanged<int>? onRemoveSlide;
  final Widget? annotationColorRail;
  final Widget? whiteboardPageStrip;
  final bool whiteboardCursorMode;
  final VoidCallback? onSelectCursorTool;
  final VoidCallback? onWhiteboard;
  final VoidCallback? onShare;
  final bool starting;
  final ProjectionInvitationMode projectionInvitationMode;
  final ValueChanged<ProjectionInvitationMode>? onProjectionInvitationMode;
  final bool projectionOpen;
  final bool spotlightEnabled;
  final VoidCallback? onSpotlightToggle;
  final bool? sharing;
  final bool? isSharing;
  final int connections;
  final AudienceNavigation? navigation;
  final VoidCallback? onRemote;
  final VoidCallback? onAudienceSettings;
  final Widget? stopwatch;
  final Widget? invitation;
  final Widget annotationToolbar;
  final bool annotationPaletteOpen;
  final VoidCallback onToggleAnnotationPalette;
  final Widget Function(Widget child) annotationSurface;
  final ValueListenable<LaserMark?> laser;
  final bool laserEnabled;
  final LaserShortcut laserShortcut;
  final void Function(LaserPoint?, int revision, bool tracing) onLaserPoint;
  final VoidCallback onLaserToggle, onLaserSettings;
  final ValueChanged<int> onSelect;
  final VoidCallback? onGoToSlide;
  final VoidCallback onPrevious, onNext, onBlack;

  bool get effectiveIsSharing => isSharing ?? sharing ?? false;
  AudienceNavigation get effectiveNavigation =>
      navigation ?? snapshot.navigation;

  @override
  State<LivePanel> createState() => _LivePanelState();
}

class _LivePanelState extends State<LivePanel> {
  _RightSidebarTab _rightTab = _RightSidebarTab.lesson;
  ClassroomToolTab _toolTab = ClassroomToolTab.questions;

  PresentationSnapshot get snapshot => widget.snapshot;
  ClassroomSnapshot get classroom => widget.classroom;
  bool get effectiveIsSharing => widget.effectiveIsSharing;
  AudienceNavigation get effectiveNavigation => widget.effectiveNavigation;

  ClassroomInteractionActions get _effectiveActions {
    final provided = widget.classroomActions;
    if (provided != null) return provided;
    return ClassroomInteractionActions(
      onSendSnippet: widget.onSendSnippet,
      onRemoveSnippet: widget.onRemoveSnippet,
      onClearSnippets: widget.onClearSnippets,
      onStartActivityTimer: widget.onStartActivityTimer,
      onToggleActivityTimerPause: widget.onToggleActivityTimerPause,
      onAddActivityTimerTime: widget.onAddActivityTimerTime,
      onSetActivityTimerDisplayMode: widget.onSetActivityTimerDisplayMode,
      onSetActivityTimerSoundEnabled: widget.onSetActivityTimerSoundEnabled,
      onClearActivityTimer: widget.onClearActivityTimer,
      onStartQuickPoll: widget.onStartQuickPoll,
      onTogglePollProjection: widget.onTogglePollProjection,
      onTogglePollStudentResults: widget.onTogglePollStudentResults,
      onCloseQuickPoll: widget.onCloseQuickPoll,
      onClearQuickPoll: widget.onClearQuickPoll,
      onJumpToSlide: widget.onSelect,
    );
  }

  bool get _hasClassroomTools =>
      widget.classroomActions != null ||
      widget.onSendSnippet != null ||
      widget.onStartActivityTimer != null ||
      widget.onStartQuickPoll != null;

  void _openInteractionTab(ClassroomToolTab tab) {
    setState(() {
      _rightTab = _RightSidebarTab.interaction;
      _toolTab = tab;
    });
  }

  void _openInteractionPopup(BuildContext context, ClassroomToolTab tab) {
    showClassroomInteractionDialog(
      context: context,
      fallback: classroom,
      actions: _effectiveActions,
      initialTab: tab,
      listenable: widget.classroomListenable,
      readClassroom: widget.readClassroom,
      readConnections: widget.readConnections ?? () => widget.connections,
      readSoundEnabled:
          widget.readInteractionSoundEnabled ??
          () => widget.interactionSoundEnabled,
    );
  }

  void _showSlides(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Ir para um slide'),
      content: SizedBox(
        width: 360,
        height: MediaQuery.sizeOf(context).height * .55,
        child: _SlideList(
          snapshot: snapshot,
          onSelect: (index) {
            widget.onSelect(index);
            Navigator.pop(context);
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fechar'),
        ),
      ],
    ),
  );

  void _showNext(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      content: SizedBox(
        width: 300,
        child: _NextSlideCard(
          snapshot: snapshot,
          onNext: () {
            Navigator.pop(context);
            widget.onNext();
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fechar'),
        ),
      ],
    ),
  );

  void _showLesson(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) {
      final notes = snapshot.currentSlide?.notes.trim() ?? '';
      var selectedMode = widget.projectionInvitationMode;
      return StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          scrollable: true,
          title: const Text('Painel da aula'),
          content: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _AudienceAccessCard(
                  isSharing: effectiveIsSharing,
                  connections: widget.connections,
                  navigation: effectiveNavigation,
                  onRemote: widget.onRemote,
                  onAudienceSettings: widget.onAudienceSettings,
                  onShare: widget.onShare == null
                      ? null
                      : () {
                          Navigator.pop(context);
                          widget.onShare!();
                        },
                  starting: widget.starting,
                  projectionInvitationMode: selectedMode,
                  onProjectionInvitationMode:
                      widget.onProjectionInvitationMode == null
                      ? null
                      : (mode) {
                          setDialogState(() => selectedMode = mode);
                          widget.onProjectionInvitationMode!(mode);
                        },
                ),
                if (notes.isNotEmpty && !snapshot.isWhiteboard) ...[
                  const SizedBox(height: 12),
                  _PresenterNotesCard(notes: notes),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Fechar'),
            ),
          ],
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final theme = Theme.of(context);
      final palette = AppPalette.of(context);
      final deck = snapshot.presentation!;
      final hasSlides = deck.slides.isNotEmpty;
      final rail = hasSlides && bounds.maxWidth >= 860;
      final showSidePanel = bounds.maxWidth >= 1216;
      final gutter = rail ? 20.0 : 12.0;
      final scrollWorkspace =
          bounds.maxHeight < (bounds.maxWidth < 640 ? 700 : 580) ||
          MediaQuery.textScalerOf(context).scale(16) > 22;
      final frame = snapshot.currentFrame;
      final slide = snapshot.currentSlide;
      final showWhiteboard =
          snapshot.isWhiteboard || frame == null || slide == null;
      final stepCount = (slide?.frames.length ?? 1) - 1;
      final stageWidth =
          bounds.maxWidth -
          (rail ? 189 : 0) -
          (showSidePanel ? 304 : 0) -
          gutter * 2;
      final fittedStageHeight =
          (stageWidth - 20) /
              (showWhiteboard
                  ? whiteboardSize.aspectRatio
                  : frame.width / frame.height) +
          20;
      final compactStageHeight = fittedStageHeight
          .clamp(150.0, (bounds.maxHeight * .65).clamp(150.0, 400.0))
          .toDouble();
      final alert = widget.interactionAlert;
      final stage = ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
        child: ColoredBox(
          color: snapshot.isBlack ? Colors.black : palette.dark,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (snapshot.isBlack)
                const _BlackoutNotice()
              else
                Center(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      showWhiteboard ? 16 : 10,
                      showWhiteboard ? 14 : 10,
                      (!snapshot.isBlack &&
                              widget.annotationPaletteOpen &&
                              widget.annotationColorRail != null &&
                              showWhiteboard)
                          ? 60
                          : (showWhiteboard ? 16 : 10),
                      showWhiteboard ? 14 : 10,
                    ),
                    child: showWhiteboard
                        ? Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: palette.darkBorder.withValues(
                                  alpha: 0.9,
                                ),
                                width: 1.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.42),
                                  blurRadius: 22,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Stack(
                              children: [
                                Whiteboard(
                                  background: snapshot.whiteboardBackground,
                                  backgroundImage:
                                      snapshot.whiteboardImage == null
                                      ? null
                                      : Image.file(
                                          File(snapshot.whiteboardImage!.path),
                                          fit: BoxFit.contain,
                                        ),
                                  backgroundImagePlacement:
                                      snapshot.whiteboardImagePlacement,
                                ),
                                Positioned.fill(
                                  child: widget.annotationSurface(
                                    PresenterLaserInput(
                                      slideSize: whiteboardSize,
                                      enabled:
                                          widget.laserEnabled ||
                                          widget.spotlightEnabled,
                                      position: widget.laser,
                                      mouseButton:
                                          widget.laserShortcut.mouseButton,
                                      onPoint: (point, tracing) =>
                                          widget.onLaserPoint(
                                            point,
                                            snapshot.revision,
                                            tracing,
                                          ),
                                      onToggle: widget.onLaserToggle,
                                    ),
                                  ),
                                ),
                                Positioned.fill(
                                  child: LaserOverlay(
                                    position: widget.laser,
                                    slideSize: whiteboardSize,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : Stack(
                            children: [
                              SlidePreview(slide: slide, frame: frame),
                              Positioned.fill(
                                child: widget.annotationSurface(
                                  PresenterLaserInput(
                                    slideSize: Size(
                                      frame.width.toDouble(),
                                      frame.height.toDouble(),
                                    ),
                                    enabled:
                                        widget.laserEnabled ||
                                        widget.spotlightEnabled,
                                    position: widget.laser,
                                    mouseButton:
                                        widget.laserShortcut.mouseButton,
                                    onPoint: (point, tracing) =>
                                        widget.onLaserPoint(
                                          point,
                                          snapshot.revision,
                                          tracing,
                                        ),
                                    onToggle: widget.onLaserToggle,
                                  ),
                                ),
                              ),
                              Positioned.fill(
                                child: LaserOverlay(
                                  position: widget.laser,
                                  slideSize: Size(
                                    frame.width.toDouble(),
                                    frame.height.toDouble(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              if (!snapshot.isBlack && showWhiteboard)
                Positioned(
                  top: 10,
                  left: 12,
                  right:
                      (widget.annotationPaletteOpen &&
                          widget.annotationColorRail != null)
                      ? 58
                      : 12,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      IgnorePointer(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.62),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.draw_outlined,
                                size: 13,
                                color: palette.accent,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  snapshot.whiteboardPageCount > 1
                                      ? 'Quadro · Página ${snapshot.whiteboardPage + 1}/${snapshot.whiteboardPageCount}'
                                      : 'Quadro branco',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (snapshot.whiteboardImage != null)
                        widget.whiteboardCursorMode
                            ? IgnorePointer(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.62),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: palette.accent.withValues(
                                        alpha: 0.45,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    'Arraste para mover · Cantos para redimensionar',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: Colors.white.withValues(
                                        alpha: 0.92,
                                      ),
                                    ),
                                  ),
                                ),
                              )
                            : Material(
                                color: Colors.black.withValues(alpha: 0.68),
                                shape: StadiumBorder(
                                  side: BorderSide(
                                    color: palette.accent.withValues(
                                      alpha: 0.6,
                                    ),
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  onTap: widget.onSelectCursorTool,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.open_with_rounded,
                                          size: 13,
                                          color: palette.accent,
                                        ),
                                        const SizedBox(width: 5),
                                        const Flexible(
                                          child: Text(
                                            'Mover imagem (V)',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                    ],
                  ),
                ),
              if (!snapshot.isBlack &&
                  widget.annotationPaletteOpen &&
                  widget.annotationColorRail != null)
                Positioned(
                  right: 10,
                  top: 10,
                  bottom: 10,
                  child: Center(child: widget.annotationColorRail!),
                ),
              if (alert != null)
                Positioned(
                  top: 12,
                  right:
                      (!snapshot.isBlack &&
                          widget.annotationPaletteOpen &&
                          widget.annotationColorRail != null)
                      ? 58
                      : 12,
                  left: 12,
                  child: Align(
                    alignment: Alignment.topRight,
                    child: _InteractionAlertBanner(
                      alert: alert,
                      onOpen: () {
                        final targetTab =
                            alert.kind == ClassroomAlertKind.handRaised
                            ? ClassroomToolTab.hands
                            : ClassroomToolTab.questions;
                        widget.onDismissInteractionAlert?.call();
                        if (showSidePanel) {
                          _openInteractionTab(targetTab);
                        } else {
                          _openInteractionPopup(context, targetTab);
                        }
                      },
                      onDismiss: widget.onDismissInteractionAlert,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
      final workspace = <Widget>[
        if (!showSidePanel) ...[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (!snapshot.isWhiteboard && hasSlides)
                OutlinedButton.icon(
                  onPressed: () => _showNext(context),
                  icon: const Icon(Icons.preview_outlined),
                  label: const Text('A seguir'),
                ),
              if (!rail && hasSlides)
                OutlinedButton.icon(
                  onPressed: snapshot.isWhiteboard
                      ? null
                      : () => _showSlides(context),
                  icon: const Icon(Icons.view_list_outlined),
                  label: const Text('Todos os slides'),
                ),
              IconButton.outlined(
                tooltip: 'Painel da aula',
                onPressed: () => _showLesson(context),
                icon: const Icon(Icons.dashboard_outlined),
              ),
              if (_hasClassroomTools)
                ClassroomToolsCompactBar(
                  classroom: classroom,
                  compactIcons: bounds.maxWidth < 640,
                  classroomListenable: widget.classroomListenable,
                  readClassroom: widget.readClassroom,
                  onOpenInteractionPopup: (tab) =>
                      _openInteractionPopup(context, tab),
                  onSendSnippet: widget.onSendSnippet,
                  onRemoveSnippet: widget.onRemoveSnippet,
                  onClearSnippets: widget.onClearSnippets,
                  onStartActivityTimer: widget.onStartActivityTimer,
                  onToggleActivityTimerPause: widget.onToggleActivityTimerPause,
                  onAddActivityTimerTime: widget.onAddActivityTimerTime,
                  onSetActivityTimerDisplayMode:
                      widget.onSetActivityTimerDisplayMode,
                  onSetActivityTimerSoundEnabled:
                      widget.onSetActivityTimerSoundEnabled,
                  onClearActivityTimer: widget.onClearActivityTimer,
                  onStartQuickPoll: widget.onStartQuickPoll,
                  onTogglePollProjection: widget.onTogglePollProjection,
                  onTogglePollStudentResults: widget.onTogglePollStudentResults,
                  onCloseQuickPoll: widget.onCloseQuickPoll,
                  onClearQuickPoll: widget.onClearQuickPoll,
                ),
              LessonAudienceStatus(
                sharing: effectiveIsSharing,
                connections: widget.connections,
              ),
              if (widget.onRemote != null)
                IconButton.outlined(
                  tooltip: 'Controle pelo celular',
                  onPressed: widget.onRemote,
                  icon: const Icon(Icons.phone_android),
                ),
              ?widget.invitation,
              widget.stopwatch ?? const LessonStopwatch(),
              if (deck.isStaticPptx) const StatusBadge('PPTX estático'),
            ],
          ),
          const SizedBox(height: 8),
        ],
        if (scrollWorkspace)
          SizedBox(height: compactStageHeight, child: stage)
        else
          Expanded(child: stage),
        if (snapshot.isWhiteboard &&
            snapshot.whiteboardPageCount > 1 &&
            widget.whiteboardPageStrip != null)
          widget.whiteboardPageStrip!,
        if (stepCount > 0 && !snapshot.isWhiteboard)
          ColoredBox(
            color: palette.darkSurface,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: SlideStepIndicator(
                stepCount: stepCount,
                currentStep: snapshot.stepIndex,
              ),
            ),
          ),
      ];
      final notes = snapshot.currentSlide?.notes.trim() ?? '';
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (rail) ...[
            SizedBox(
              width: 188,
              child: ColoredBox(
                color: theme.colorScheme.surface,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                      child: Text(
                        'Slides · ${deck.slides.length}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Expanded(
                      child: _SlideList(
                        snapshot: snapshot,
                        onSelect: widget.onSelect,
                        onRemoveSlide: widget.onRemoveSlide,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const VerticalDivider(width: 1, thickness: 1),
          ],
          Expanded(
            child: Padding(
              padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (scrollWorkspace)
                    Expanded(
                      child: SingleChildScrollView(
                        primary: false,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: workspace,
                        ),
                      ),
                    )
                  else
                    ...workspace,
                  _LiveBottomBar(
                    snapshot: snapshot,
                    annotationToolbar: widget.annotationToolbar,
                    annotationPaletteOpen: widget.annotationPaletteOpen,
                    onToggleAnnotationPalette: widget.onToggleAnnotationPalette,
                    laserEnabled: widget.laserEnabled,
                    spotlightEnabled: widget.spotlightEnabled,
                    laserShortcut: widget.laserShortcut,
                    onLaserToggle: widget.onLaserToggle,
                    onSpotlightToggle: widget.onSpotlightToggle,
                    onLaserSettings: widget.onLaserSettings,
                    onPrevious: widget.onPrevious,
                    onNext: widget.onNext,
                    onGoToSlide: widget.onGoToSlide,
                    onBlack: widget.onBlack,
                    onWhiteboard: widget.onWhiteboard,
                    onRemoveSlide: widget.onRemoveSlide,
                  ),
                ],
              ),
            ),
          ),
          if (showSidePanel)
            SizedBox(
              width: 304,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 14, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_hasClassroomTools) ...[
                      _RightSidebarTabBar(
                        selected: _rightTab,
                        attentionCount: classroom.attentionCount,
                        hasActiveTool:
                            classroom.poll != null || classroom.timer != null,
                        hasRaisedHands: classroom.raisedHandCount > 0,
                        onSelect: (tab) {
                          if (tab == _RightSidebarTab.interaction) {
                            widget.onDismissInteractionAlert?.call();
                          }
                          setState(() => _rightTab = tab);
                        },
                        onOpenPopup: () =>
                            _openInteractionPopup(context, _toolTab),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Expanded(
                      child: SingleChildScrollView(
                        primary: false,
                        child: _hasClassroomTools &&
                                _rightTab == _RightSidebarTab.interaction
                            ? ClassroomToolsCard(
                                classroom: classroom,
                                classroomListenable: widget.classroomListenable,
                                readClassroom: widget.readClassroom,
                                connections: widget.connections,
                                selectedTab: _toolTab,
                                onTabChanged: (tab) =>
                                    setState(() => _toolTab = tab),
                                interactionSoundEnabled:
                                    widget.interactionSoundEnabled,
                                onOpenPopup: (tab) =>
                                    _openInteractionPopup(context, tab),
                                actions: _effectiveActions,
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (_hasClassroomTools &&
                                      (classroom.raisedHandCount > 0 ||
                                          classroom.pendingQuestionCount >
                                              0)) ...[
                                    _LessonAttentionBanner(
                                      raisedHands: classroom.raisedHandCount,
                                      pendingQuestions:
                                          classroom.pendingQuestionCount,
                                      onTap: () => _openInteractionTab(
                                        classroom.raisedHandCount > 0
                                            ? ClassroomToolTab.hands
                                            : ClassroomToolTab.questions,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                  ],
                                  if (!snapshot.isWhiteboard && hasSlides)
                                    _NextSlideCard(
                                      snapshot: snapshot,
                                      onNext: widget.onNext,
                                    ),
                                  if (!snapshot.isWhiteboard && hasSlides)
                                    const SizedBox(height: 12),
                                  _AudienceAccessCard(
                                    isSharing: effectiveIsSharing,
                                    connections: widget.connections,
                                    navigation: effectiveNavigation,
                                    invitation: widget.invitation,
                                    onRemote: widget.onRemote,
                                    onAudienceSettings:
                                        widget.onAudienceSettings,
                                    onShare: widget.onShare,
                                    starting: widget.starting,
                                    projectionInvitationMode:
                                        widget.projectionInvitationMode,
                                    onProjectionInvitationMode:
                                        widget.onProjectionInvitationMode,
                                  ),
                                  if (notes.isNotEmpty &&
                                      !snapshot.isWhiteboard &&
                                      hasSlides) ...[
                                    const SizedBox(height: 12),
                                    _PresenterNotesCard(notes: notes),
                                  ],
                                  if (deck.isStaticPptx) ...[
                                    const SizedBox(height: 12),
                                    const Align(
                                      alignment: Alignment.centerLeft,
                                      child: StatusBadge('PPTX estático'),
                                    ),
                                  ],
                                ],
                              ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Material(
                      color: theme.colorScheme.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: theme.dividerColor),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Center(
                          child: widget.stopwatch ?? const LessonStopwatch(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _RightSidebarTabBar extends StatelessWidget {
  const _RightSidebarTabBar({
    required this.selected,
    required this.attentionCount,
    required this.hasActiveTool,
    required this.hasRaisedHands,
    required this.onSelect,
    required this.onOpenPopup,
  });

  final _RightSidebarTab selected;
  final int attentionCount;
  final bool hasActiveTool;
  final bool hasRaisedHands;
  final ValueChanged<_RightSidebarTab> onSelect;
  final VoidCallback onOpenPopup;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final palette = AppPalette.of(context);
    final dark = theme.brightness == Brightness.dark;
    final badgeColor = hasRaisedHands
        ? (dark ? AppColors.warningDark : AppColors.warning)
        : colors.primary;

    Widget buildTab({
      required _RightSidebarTab tab,
      required IconData icon,
      required String label,
      Widget? trailing,
    }) {
      final isSelected = selected == tab;
      final fg = isSelected ? colors.primary : palette.muted;
      return Expanded(
        child: Material(
          color: isSelected
              ? colors.primary.withValues(alpha: 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onSelect(tab),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 16, color: fg),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: isSelected ? colors.onSurface : palette.muted,
                      ),
                    ),
                  ),
                  if (trailing != null) ...[const SizedBox(width: 5), trailing],
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        Expanded(
          child: Material(
            color: theme.colorScheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: theme.dividerColor),
            ),
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: Row(
                children: [
                  buildTab(
                    tab: _RightSidebarTab.lesson,
                    icon: Icons.slideshow_outlined,
                    label: 'Aula',
                  ),
                  buildTab(
                    tab: _RightSidebarTab.interaction,
                    icon: Icons.forum_outlined,
                    label: 'Interação',
                    trailing: attentionCount > 0
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5.5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: badgeColor,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              attentionCount > 99 ? '99+' : '$attentionCount',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color:
                                    ThemeData.estimateBrightnessForColor(
                                          badgeColor,
                                        ) ==
                                        Brightness.dark
                                    ? Colors.white
                                    : Colors.black,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          )
                        : hasActiveTool
                        ? Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: colors.primary,
                              shape: BoxShape.circle,
                            ),
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Material(
          color: theme.colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: theme.dividerColor),
          ),
          clipBehavior: Clip.antiAlias,
          child: IconButton(
            tooltip: 'Abrir interação em janela pop-up',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            onPressed: onOpenPopup,
            icon: Icon(
              Icons.open_in_new_rounded,
              size: 17,
              color: palette.muted,
            ),
          ),
        ),
      ],
    );
  }
}

class _LessonAttentionBanner extends StatelessWidget {
  const _LessonAttentionBanner({
    required this.raisedHands,
    required this.pendingQuestions,
    required this.onTap,
  });

  final int raisedHands;
  final int pendingQuestions;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final accent = raisedHands > 0
        ? (dark ? AppColors.warningDark : AppColors.warning)
        : colors.primary;
    final parts = <String>[
      if (raisedHands > 0)
        '$raisedHands ${raisedHands == 1 ? 'mão' : 'mãos'}',
      if (pendingQuestions > 0)
        '$pendingQuestions ${pendingQuestions == 1 ? 'dúvida' : 'dúvidas'}',
    ];

    return Material(
      color: accent.withValues(alpha: 0.14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: accent.withValues(alpha: 0.45)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Icon(
                raisedHands > 0
                    ? Icons.pan_tool_rounded
                    : Icons.help_outline_rounded,
                size: 16,
                color: accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  parts.join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
              Text(
                'Ver',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
              const SizedBox(width: 2),
              Icon(Icons.chevron_right_rounded, size: 16, color: accent),
            ],
          ),
        ),
      ),
    );
  }
}

class _InteractionAlertBanner extends StatelessWidget {
  const _InteractionAlertBanner({
    required this.alert,
    required this.onOpen,
    this.onDismiss,
  });

  final ClassroomInteractionAlert alert;
  final VoidCallback onOpen;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final isHand = alert.kind == ClassroomAlertKind.handRaised;
    final accent = isHand
        ? (dark ? AppColors.warningDark : AppColors.warning)
        : colors.primary;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 340),
      child: Material(
        color: theme.colorScheme.surface.withValues(alpha: 0.96),
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: 0.45),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: accent.withValues(alpha: 0.65), width: 1.2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isHand
                        ? Icons.pan_tool_rounded
                        : Icons.help_outline_rounded,
                    size: 16,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        alert.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        alert.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppPalette.of(context).muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                TextButton(
                  onPressed: onOpen,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 30),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    visualDensity: VisualDensity.compact,
                    foregroundColor: accent,
                  ),
                  child: const Text('Ver'),
                ),
                if (onDismiss != null)
                  IconButton(
                    tooltip: 'Dispensar',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: onDismiss,
                    icon: const Icon(Icons.close_rounded, size: 16),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NextSlideCard extends StatelessWidget {
  const _NextSlideCard({required this.snapshot, required this.onNext});

  final PresentationSnapshot snapshot;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final next = snapshot.nextPosition;
    final step = next?.slideIndex == snapshot.slideIndex;
    final slide = next == null
        ? null
        : snapshot.presentation!.slides[next.slideIndex];
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: theme.dividerColor),
    );

    final Widget content = Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    next == null
                        ? 'A seguir'
                        : 'A seguir · ${next.slideIndex + 1}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              if (next != null) const Icon(Icons.arrow_forward, size: 18),
            ],
          ),
          if (step) ...[
            const SizedBox(height: 2),
            Text(
              'Próxima etapa · ${next!.stepIndex}',
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 8),
          if (slide != null && next != null)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 148),
              child: Center(
                heightFactor: 1,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: palette.border),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SlidePreview(
                      slide: slide,
                      frame: slide.frames[next.stepIndex],
                      thumbnail: true,
                    ),
                  ),
                ),
              ),
            )
          else
            Text(
              'Último slide da apresentação.',
              style: theme.textTheme.bodySmall,
            ),
        ],
      ),
    );

    return Material(
      color: theme.colorScheme.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: next == null
          ? content
          : Tooltip(
              message: step
                  ? 'Avançar para a próxima etapa'
                  : 'Avançar para o próximo slide',
              child: InkWell(
                customBorder: shape,
                onTap: onNext,
                child: content,
              ),
            ),
    );
  }
}

class _AudienceAccessCard extends StatelessWidget {
  const _AudienceAccessCard({
    required this.isSharing,
    required this.connections,
    required this.navigation,
    this.invitation,
    this.onRemote,
    this.onAudienceSettings,
    this.onShare,
    this.starting = false,
    this.projectionInvitationMode = ProjectionInvitationMode.off,
    this.onProjectionInvitationMode,
  });

  final bool isSharing;
  final int connections;
  final AudienceNavigation navigation;
  final Widget? invitation;
  final VoidCallback? onRemote;
  final VoidCallback? onAudienceSettings;
  final VoidCallback? onShare;
  final bool starting;
  final ProjectionInvitationMode projectionInvitationMode;
  final ValueChanged<ProjectionInvitationMode>? onProjectionInvitationMode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final dark = theme.brightness == Brightness.dark;

    final statusText = isSharing
        ? '● Ao vivo · $connections conectado(s)'
        : 'Apresentação local';

    final modeLabel = switch (navigation) {
      AudienceNavigation.live => 'Somente ao vivo',
      AudienceNavigation.review => 'Revisão',
      AudienceNavigation.free => 'Livre',
    };

    return Material(
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: theme.dividerColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Turma e acesso',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                label: statusText,
                child: Tooltip(
                  message: statusText,
                  child: LessonAudienceStatus(
                    sharing: isSharing,
                    connections: connections,
                  ),
                ),
              ),
            ),
            if (isSharing) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Material(
                  color: dark ? palette.darkSurface : palette.canvas,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(color: palette.border),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: onAudienceSettings,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.navigation_outlined,
                            size: 14,
                            color: palette.muted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            modeLabel,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: dark ? palette.darkText : palette.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
            if (!isSharing) ...[
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: starting ? null : onShare,
                icon: starting
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.wifi_tethering, size: 18),
                label: Text(
                  starting ? 'Preparando…' : 'Compartilhar com a turma',
                  textAlign: TextAlign.center,
                ),
              ),
            ],
            if (isSharing && onProjectionInvitationMode != null) ...[
              const SizedBox(height: 10),
              Text(
                'QR no telão',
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
                  for (final (mode, label) in const [
                    (ProjectionInvitationMode.off, 'Oculto'),
                    (ProjectionInvitationMode.corner, 'Canto'),
                    (ProjectionInvitationMode.fullscreen, 'Tela cheia'),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: projectionInvitationMode == mode,
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onSelected: (_) => onProjectionInvitationMode!(mode),
                    ),
                ],
              ),
            ],
            if (invitation != null) ...[const SizedBox(height: 8), invitation!],
            if (onRemote != null) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: onRemote,
                  icon: const Icon(Icons.phone_android, size: 18),
                  label: const Text('Controle pelo celular'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PresenterNotesCard extends StatefulWidget {
  const _PresenterNotesCard({required this.notes});

  final String notes;

  @override
  State<_PresenterNotesCard> createState() => _PresenterNotesCardState();
}

class _PresenterNotesCardState extends State<_PresenterNotesCard> {
  double _textScale = 1;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(
      height: 1.45,
      fontSize: (theme.textTheme.bodyMedium?.fontSize ?? 14) * _textScale,
    );
    return Material(
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: theme.dividerColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text('Notas', style: theme.textTheme.titleSmall),
                  ),
                ),
                IconButton(
                  tooltip: 'Diminuir o texto das notas',
                  onPressed: _textScale > .8
                      ? () => setState(
                          () => _textScale = (_textScale - .2).clamp(.8, 1.8),
                        )
                      : null,
                  icon: const Icon(Icons.text_decrease),
                ),
                IconButton(
                  tooltip: 'Aumentar o texto das notas',
                  onPressed: _textScale < 1.8
                      ? () => setState(
                          () => _textScale = (_textScale + .2).clamp(.8, 1.8),
                        )
                      : null,
                  icon: const Icon(Icons.text_increase),
                ),
                IconButton(
                  tooltip: 'Expandir notas',
                  icon: const Icon(Icons.open_in_full),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (context) => AlertDialog(
                      scrollable: true,
                      title: const Text('Notas do apresentador'),
                      content: SizedBox(
                        width: 680,
                        child: SelectableText(widget.notes, style: style),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Fechar'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 180),
              child: SingleChildScrollView(
                child: SelectableText(widget.notes, style: style),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveBottomBar extends StatelessWidget {
  const _LiveBottomBar({
    required this.snapshot,
    required this.annotationToolbar,
    required this.annotationPaletteOpen,
    required this.onToggleAnnotationPalette,
    required this.laserEnabled,
    this.spotlightEnabled = false,
    required this.laserShortcut,
    required this.onLaserToggle,
    this.onSpotlightToggle,
    required this.onLaserSettings,
    required this.onPrevious,
    required this.onNext,
    required this.onGoToSlide,
    required this.onBlack,
    required this.onWhiteboard,
    this.onRemoveSlide,
  });

  final PresentationSnapshot snapshot;
  final Widget annotationToolbar;
  final bool annotationPaletteOpen;
  final VoidCallback onToggleAnnotationPalette;
  final bool laserEnabled;
  final bool spotlightEnabled;
  final LaserShortcut laserShortcut;
  final VoidCallback onLaserToggle, onLaserSettings;
  final VoidCallback? onSpotlightToggle;
  final VoidCallback onPrevious, onNext, onBlack;
  final VoidCallback? onWhiteboard, onGoToSlide;
  final ValueChanged<int>? onRemoveSlide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
        side: BorderSide(color: theme.dividerColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (annotationPaletteOpen) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
              child: annotationToolbar,
            ),
            const Divider(height: 1),
          ],
          Padding(
            padding: const EdgeInsets.all(8),
            child: LayoutBuilder(
              builder: (context, bounds) {
                final largeText =
                    MediaQuery.textScalerOf(context).scale(14) > 19;
                final iconOnly = bounds.maxWidth < 590 || largeText;

                final leftBlock = _SlideNavigation(
                  snapshot: snapshot,
                  onPrevious: onPrevious,
                  onNext: onNext,
                  onGoToSlide: onGoToSlide,
                  iconOnly: iconOnly,
                );

                final centerBlock = _PresentationTools(
                  snapshot: snapshot,
                  annotationPaletteOpen: annotationPaletteOpen,
                  onToggleAnnotationPalette: onToggleAnnotationPalette,
                  laserEnabled: laserEnabled,
                  spotlightEnabled: spotlightEnabled,
                  laserShortcut: laserShortcut,
                  onLaserToggle: onLaserToggle,
                  onSpotlightToggle: onSpotlightToggle,
                  onLaserSettings: onLaserSettings,
                  onWhiteboard: onWhiteboard,
                );

                final rightBlock = _BlackoutButton(
                  snapshot: snapshot,
                  onPressed: onBlack,
                  iconOnly: bounds.maxWidth < 360 || largeText,
                );

                final canRemoveSlide =
                    !snapshot.isWhiteboard &&
                    (snapshot.currentSlide?.removable ?? false) &&
                    (snapshot.presentation?.slides.length ?? 0) > 1 &&
                    onRemoveSlide != null;

                return Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    leftBlock,
                    if (canRemoveSlide)
                      iconOnly
                          ? IconButton.outlined(
                              tooltip: 'Remover slide colado',
                              onPressed: () =>
                                  onRemoveSlide!(snapshot.slideIndex),
                              icon: const Icon(Icons.delete_outline),
                            )
                          : Tooltip(
                              message: 'Remover slide colado',
                              child: OutlinedButton.icon(
                                onPressed: () =>
                                    onRemoveSlide!(snapshot.slideIndex),
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 18,
                                ),
                                label: const Text('Remover slide'),
                              ),
                            ),
                    centerBlock,
                    rightBlock,
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SlideNavigation extends StatelessWidget {
  const _SlideNavigation({
    required this.snapshot,
    required this.onPrevious,
    required this.onNext,
    required this.onGoToSlide,
    required this.iconOnly,
  });

  final PresentationSnapshot snapshot;
  final VoidCallback onPrevious, onNext;
  final VoidCallback? onGoToSlide;
  final bool iconOnly;

  @override
  Widget build(BuildContext context) {
    final total = snapshot.presentation?.slides.length ?? 0;
    if (total == 0) {
      return Semantics(
        liveRegion: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.co_present_outlined,
                size: 18,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                'Quadro branco',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      );
    }
    final previous = snapshot.previousPosition;
    final next = snapshot.nextPosition;
    final previousLabel = previous?.slideIndex == snapshot.slideIndex
        ? 'Etapa anterior'
        : 'Anterior';
    final nextLabel = next?.slideIndex == snapshot.slideIndex
        ? 'Próxima etapa'
        : 'Próximo';
    final previousTip = '$previousLabel (← ou Page Up)';
    final nextTip = '$nextLabel (→, Page Down ou Espaço)';
    final number = snapshot.slideIndex + 1;
    final count = Semantics(
      liveRegion: true,
      child: Text(
        '$number / $total',
        semanticsLabel: 'Slide $number de $total',
        style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (iconOnly)
          IconButton.outlined(
            tooltip: previousTip,
            onPressed: previous == null ? null : onPrevious,
            icon: const Icon(Icons.arrow_back),
          )
        else
          Tooltip(
            message: previousTip,
            child: OutlinedButton.icon(
              onPressed: previous == null ? null : onPrevious,
              icon: const Icon(Icons.arrow_back),
              label: Text(previousLabel),
            ),
          ),
        if (onGoToSlide == null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: count,
          )
        else
          Tooltip(
            message:
                '${GoToSlideDialog.actionLabel} (${GoToSlideDialog.shortcutLabel})',
            child: TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 44),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              onPressed: onGoToSlide,
              child: count,
            ),
          ),
        if (iconOnly)
          IconButton.filled(
            tooltip: nextTip,
            onPressed: next == null ? null : onNext,
            style: IconButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
            ),
            icon: const Icon(Icons.arrow_forward),
          )
        else
          Tooltip(
            message: nextTip,
            child: FilledButton.icon(
              onPressed: next == null ? null : onNext,
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_forward),
              label: Text(nextLabel),
            ),
          ),
      ],
    );
  }
}

class _PresentationTools extends StatelessWidget {
  const _PresentationTools({
    required this.snapshot,
    required this.annotationPaletteOpen,
    required this.onToggleAnnotationPalette,
    required this.laserEnabled,
    this.spotlightEnabled = false,
    required this.laserShortcut,
    required this.onLaserToggle,
    this.onSpotlightToggle,
    required this.onLaserSettings,
    required this.onWhiteboard,
  });

  final PresentationSnapshot snapshot;
  final bool annotationPaletteOpen;
  final VoidCallback onToggleAnnotationPalette;
  final bool laserEnabled;
  final bool spotlightEnabled;
  final LaserShortcut laserShortcut;
  final VoidCallback onLaserToggle, onLaserSettings;
  final VoidCallback? onSpotlightToggle;
  final VoidCallback? onWhiteboard;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final action = theme.colorScheme.primary;
    final toolStyle =
        IconButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ).copyWith(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.selected) &&
                    !states.contains(WidgetState.disabled)
                ? action.withValues(alpha: .12)
                : null,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.selected) &&
                    !states.contains(WidgetState.disabled)
                ? action
                : null,
          ),
          side: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.selected) &&
                    !states.contains(WidgetState.disabled)
                ? BorderSide(color: action, width: 1.5)
                : null,
          ),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: theme.dividerColor),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                onPressed: snapshot.isBlack ? null : onLaserToggle,
                tooltip: 'Laser (${laserShortcutLabel(laserShortcut)})',
                isSelected: laserEnabled && !snapshot.isBlack,
                style: toolStyle,
                icon: const Icon(Icons.ads_click),
              ),
              const SizedBox(
                height: 24,
                child: VerticalDivider(width: 1, thickness: 1),
              ),
              IconButton(
                onPressed: onLaserSettings,
                tooltip: 'Configurar laser',
                style: toolStyle,
                icon: const Icon(Icons.tune, size: 20),
              ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        IconButton(
          onPressed: snapshot.isBlack ? null : onSpotlightToggle,
          tooltip: 'Holofote · S',
          isSelected: spotlightEnabled && !snapshot.isBlack,
          style: toolStyle,
          icon: const Icon(Icons.highlight_outlined),
        ),
        const SizedBox(width: 6),
        if (!snapshot.isWhiteboard)
          IconButton(
            onPressed: snapshot.isBlack ? null : onToggleAnnotationPalette,
            tooltip: 'Anotar',
            isSelected: annotationPaletteOpen && !snapshot.isBlack,
            style: toolStyle,
            icon: const Icon(Icons.draw_outlined),
          ),
        const SizedBox(width: 2),
        IconButton(
          tooltip: snapshot.isWhiteboard && onWhiteboard != null
              ? 'Voltar aos slides · W'
              : 'Quadro branco · W',
          isSelected: snapshot.isWhiteboard && !snapshot.isBlack,
          onPressed: onWhiteboard,
          style: toolStyle,
          icon: const Icon(Icons.co_present_outlined),
        ),
      ],
    );
  }
}

class _BlackoutButton extends StatelessWidget {
  const _BlackoutButton({
    required this.snapshot,
    required this.onPressed,
    required this.iconOnly,
  });

  final PresentationSnapshot snapshot;
  final VoidCallback onPressed;
  final bool iconOnly;

  @override
  Widget build(BuildContext context) {
    final active = snapshot.isBlack;
    final label = active
        ? (snapshot.isWhiteboard ? 'Voltar ao quadro' : 'Voltar aos slides')
        : 'Tela preta';
    final icon = Icon(
      active ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
    );
    final dark = Theme.of(context).brightness == Brightness.dark;
    final background = dark
        ? AppColors.warningDarkSurface
        : AppColors.warningSurface;
    final foreground = dark ? AppColors.warningDark : AppColors.warning;
    return Semantics(
      toggled: active,
      child: iconOnly
          ? IconButton.outlined(
              tooltip: '$label (B)',
              isSelected: active,
              onPressed: onPressed,
              style: active
                  ? IconButton.styleFrom(
                      backgroundColor: background,
                      foregroundColor: foreground,
                    )
                  : null,
              icon: icon,
            )
          : Tooltip(
              message: '$label (B)',
              child: OutlinedButton.icon(
                onPressed: onPressed,
                style: active
                    ? OutlinedButton.styleFrom(
                        backgroundColor: background,
                        foregroundColor: foreground,
                      )
                    : null,
                icon: icon,
                label: Text(label),
              ),
            ),
    );
  }
}

class _BlackoutNotice extends StatelessWidget {
  const _BlackoutNotice();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.all(16),
        child: Semantics(
          liveRegion: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.visibility_off_outlined,
                color: Colors.white70,
                size: 32,
              ),
              const SizedBox(height: 12),
              const StatusBadge('Tela preta ativa', dark: true),
              const SizedBox(height: 8),
              Text(
                'Tela preta ativa para a turma',
                textAlign: TextAlign.center,
                style: text.titleMedium?.copyWith(color: Colors.white),
              ),
              const SizedBox(height: 4),
              Text(
                'A turma vê a tela preta · Pressione B para voltar',
                textAlign: TextAlign.center,
                style: text.bodySmall?.copyWith(color: Colors.white70),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SlideList extends StatefulWidget {
  const _SlideList({
    required this.snapshot,
    required this.onSelect,
    this.onRemoveSlide,
  });

  final PresentationSnapshot snapshot;
  final ValueChanged<int> onSelect;
  final ValueChanged<int>? onRemoveSlide;

  @override
  State<_SlideList> createState() => _SlideListState();
}

class _SlideListState extends State<_SlideList> {
  final _scroll = ScrollController();

  bool get _hasSteps => widget.snapshot.presentation!.slides.any(
    (slide) => slide.frames.length > 1,
  );
  double get _itemExtent => _hasSteps ? 148 : 136;

  @override
  void initState() {
    super.initState();
    _revealSlide();
  }

  @override
  void didUpdateWidget(_SlideList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.snapshot.slideIndex != widget.snapshot.slideIndex ||
        oldWidget.snapshot.presentation != widget.snapshot.presentation) {
      _revealSlide();
    }
  }

  void _revealSlide() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final position = _scroll.position;
      final start = widget.snapshot.slideIndex * _itemExtent;
      final end = start + _itemExtent;
      final viewport = position.viewportDimension;
      if (start < position.pixels || end > position.pixels + viewport) {
        final target = start < position.pixels ? start : end - viewport;
        _scroll.jumpTo(target.clamp(0, position.maxScrollExtent).toDouble());
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final deck = widget.snapshot.presentation!;
    final palette = AppPalette.of(context);
    final showStepTrack = _hasSteps;
    final selection = palette.selection;
    final actionColor = palette.action;
    return Scrollbar(
      controller: _scroll,
      child: ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        itemExtent: _itemExtent,
        itemCount: deck.slides.length,
        itemBuilder: (context, index) {
          final selected = index == widget.snapshot.slideIndex;
          final slide = deck.slides[index];
          final stepCount = slide.frames.length - 1;
          final title = slide.title.trim();
          final showTitle =
              title.isNotEmpty &&
              title.length <= 28 &&
              !RegExp(r'^slide\s+\d+$', caseSensitive: false).hasMatch(title) &&
              !title.contains(r'R$');
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Semantics(
              selected: selected,
              button: true,
              label:
                  'Slide ${index + 1}: ${slide.title}'
                  '${slide.hidden ? ', oculto' : ''}'
                  '${stepCount == 0 ? '' : ', $stepCount ${stepCount == 1 ? 'etapa' : 'etapas'}'}',
              child: Material(
                color: selected ? selection : Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: selected
                      ? BorderSide(color: actionColor, width: 1.5)
                      : BorderSide.none,
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  focusColor: actionColor.withValues(alpha: .18),
                  onTap: widget.snapshot.isWhiteboard
                      ? null
                      : () => widget.onSelect(index),
                  child: ExcludeSemantics(
                    child: Opacity(
                      opacity: slide.hidden ? 0.45 : 1.0,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Tooltip(
                                    message: slide.title,
                                    excludeFromSemantics: true,
                                    child: Text(
                                      showTitle
                                          ? '${index + 1}  $title'
                                          : '${index + 1}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                if (slide.removable &&
                                    deck.slides.length > 1 &&
                                    widget.onRemoveSlide != null)
                                  IconButton(
                                    tooltip: 'Remover slide colado',
                                    constraints: const BoxConstraints.tightFor(
                                      width: 24,
                                      height: 24,
                                    ),
                                    padding: EdgeInsets.zero,
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () =>
                                        widget.onRemoveSlide!(index),
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 14,
                                    ),
                                  ),
                                if (slide.hidden) ...[
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.visibility_off_outlined,
                                    size: 13,
                                    color: palette.muted,
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    'Oculto',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: palette.muted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 6),
                            Expanded(
                              child: Center(
                                child: SlidePreview(
                                  slide: slide,
                                  thumbnail: true,
                                ),
                              ),
                            ),
                            if (showStepTrack) ...[
                              const SizedBox(height: 6),
                              SizedBox(
                                height: 6,
                                child: stepCount == 0
                                    ? null
                                    : SlideStepIndicator(
                                        compact: true,
                                        stepCount: stepCount,
                                        currentStep: selected
                                            ? widget.snapshot.stepIndex
                                            : null,
                                      ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

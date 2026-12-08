import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../data/repositories/presentation/presentation_repository.dart';
import '../../data/repositories/sharing/sharing_repository.dart';
import '../../data/repositories/sharing/sharing_repository_impl.dart';
import '../../data/repositories/projection/projection_repository.dart';
import '../../data/repositories/settings/laser_preferences.dart';
import '../../data/repositories/settings/appearance_settings.dart';
import '../../data/repositories/settings/audience_download_preference.dart';
import '../../data/repositories/settings/audience_navigation_preferences.dart';
import '../../data/repositories/settings/recent_presentations.dart';
import '../../data/services/clipboard/clipboard_image_service.dart';
import '../../data/services/invitation/invitation_window_service.dart';
import '../../domain/entities/recent_presentation.dart';
import '../../domain/entities/laser.dart';
import '../../domain/entities/slide_annotation.dart';
import '../../domain/entities/audience_navigation.dart';
import '../../domain/entities/appearance_theme.dart';
import '../../domain/entities/classroom_tools.dart';
import '../../domain/entities/lesson_clock.dart';
import '../../domain/entities/projection.dart';
import '../../domain/entities/presentation.dart';
import '../../domain/entities/pptx_import.dart';
import '../../core/exceptions/unsupported_pptx_effects.dart';
import '../../core/exceptions/app_exception.dart';
import 'presenter_sound.dart';

enum PresenterPanel { home, live, reorder, sharing }

enum ClassroomAlertKind { handRaised, question }

class ClassroomInteractionAlert {
  const ClassroomInteractionAlert({
    required this.id,
    required this.kind,
    required this.title,
    required this.subtitle,
  });

  final int id;
  final ClassroomAlertKind kind;
  final String title;
  final String subtitle;
}

class PresenterViewModel extends ChangeNotifier {
  PresenterViewModel(
    this._presentation,
    this._sharing,
    this._projection, {
    this._laserPreferences,
    this._audiencePreferences,
    this._audienceDownloadPreference,
    this._clipboardImageService,
    this._recentPresentations,
    this._invitationWindow,
    this._appearance,
  }) {
    _presentation.addListener(_changed);
    _presentation.classroom.addListener(_changed);
    _presentation.classroom.onTimerFinished = _playTimerFinishedSound;
    _presentation.classroom.onQuestionSubmitted = _handleQuestionSubmitted;
    _presentation.classroom.onHandRaised = _handleHandRaised;
    _sharing.addListener(_sharingChanged);
    _projection.addListener(_projectionChanged);
    _projection.onToggleInvitation = toggleProjectionInvitation;
    _remoteSharing?.bindRemoteCallbacks(
      readProjectionQr: () => (
        available: canProjectInvitation,
        visible: projectionInvitationVisible,
      ),
      onToggleProjectionQr: toggleProjectionInvitation,
      readLaserAppearance: () => _laserSettings.appearance,
    );
  }
  final PresentationRepository _presentation;
  final SharingRepository _sharing;
  final ProjectionRepository _projection;
  final InvitationWindowService? _invitationWindow;
  final AppearanceSettings? _appearance;
  bool get canChangeAppearance => _appearance != null;
  AppearanceTheme get appearance =>
      _appearance?.value ?? AppearanceTheme.standard;
  Future<void> setAppearance(AppearanceTheme theme) async =>
      _appearance?.select(theme);
  final LaserPreferences? _laserPreferences;
  final AudienceNavigationPreferences? _audiencePreferences;
  Future<void>? _loadingAudiencePreferences;
  bool _audiencePreferenceChanged = false;
  Future<void> _savingAudiencePreferences = Future.value();
  final AudienceDownloadPreference? _audienceDownloadPreference;
  Future<void>? _loadingAudienceDownloadPreference;
  bool _downloadPreferenceChanged = false;
  Future<void> _savingAudienceDownloadPreference = Future.value();
  final ClipboardImageService? _clipboardImageService;
  final RecentPresentations? _recentPresentations;
  Future<void>? _loadingRecents;
  Future<void> _savingRecents = Future.value();
  List<RecentPresentation> _recents = const [];
  List<RecentPresentation> get recents => _recents;

  Future<void> _loadRecents() async {
    try {
      final entries = await _recentPresentations?.load();
      if (!_disposed && entries != null) {
        _recents = entries;
        _changed();
      }
    } catch (error) {
      debugPrint('Não foi possível ler os arquivos recentes: $error');
    }
  }

  void _saveRecents(Iterable<RecentPresentation> entries) {
    final updated = List<RecentPresentation>.unmodifiable(entries);
    _recents = updated;
    _savingRecents = _savingRecents.then((_) async {
      try {
        await _recentPresentations?.save(updated);
      } catch (error) {
        debugPrint('Não foi possível salvar os arquivos recentes: $error');
      }
    });
    _changed();
  }

  Future<void> removeRecent(RecentPresentation entry) async {
    await (_loadingRecents ??= _loadRecents());
    if (_disposed) return;
    _saveRecents(_recents.where((recent) => recent != entry));
  }

  Future<void> clearRecents() async {
    await (_loadingRecents ??= _loadRecents());
    if (_disposed) return;
    _saveRecents(const []);
  }

  void _rememberRecent(String title, List<String> paths) {
    if (paths.any(RecentPresentations.isTemporaryPath)) {
      return;
    }
    final normalized = paths
        .map((path) => p.normalize(p.absolute(path)))
        .toList();
    if (normalized.any(RecentPresentations.isTemporaryPath)) {
      return;
    }
    final keys = normalized.map((path) => path.toLowerCase()).toList();
    _saveRecents(
      [
        RecentPresentation(title: title, paths: normalized),
        ..._recents.where(
          (entry) => !listEquals(
            keys,
            entry.paths.map((path) => path.toLowerCase()).toList(),
          ),
        ),
      ].take(10),
    );
  }

  Future<void>? _loadingLaserSettings;
  LaserSettings _laserSettings = const LaserSettings();
  bool _laserEnabled = false;
  bool _spotlightEnabled = false;
  AnnotationTool _annotationTool = AnnotationTool.cursor;
  AnnotationTool _beforeEraser = AnnotationTool.cursor;
  AnnotationColor _annotationColor = AnnotationColor.red;
  AnnotationStrokeWidth _annotationStrokeWidth = AnnotationStrokeWidth.medium;
  AnnotationTextSize _annotationTextSize = AnnotationTextSize.medium;
  SlideAnnotation? _selectedAnnotation;

  SlideAnnotation? get selectedAnnotation =>
      committedAnnotations.contains(_selectedAnnotation)
      ? _selectedAnnotation
      : null;
  AnnotationColor get annotationColor =>
      selectedAnnotation?.color ?? _annotationColor;
  AnnotationStrokeWidth get annotationStrokeWidth =>
      selectedAnnotation?.strokeWidth ?? _annotationStrokeWidth;
  AnnotationTextSize get annotationTextSize {
    final selected = selectedAnnotation;
    return selected?.tool == AnnotationTool.text
        ? selected!.textSize ?? AnnotationTextSize.medium
        : _annotationTextSize;
  }

  void selectAnnotation(SlideAnnotation? mark) {
    if (!canAnnotate ||
        _laserEnabled ||
        _spotlightEnabled ||
        annotationTool != AnnotationTool.cursor) {
      return;
    }
    _selectedAnnotation = mark;
    _changed();
  }

  void setAnnotationColor(AnnotationColor color) {
    if (!canAnnotate) return;
    final selected = selectedAnnotation;
    _annotationColor = color;
    if (selected != null && selected.color != color) {
      final updated = selected.withColor(color);
      _selectedAnnotation = updated;
      _presentation.annotations.replaceMark(
        _annotationFrame!,
        selected,
        updated,
      );
    }
    _changed();
  }

  void setAnnotationStrokeWidth(AnnotationStrokeWidth width) {
    if (!canAnnotate) return;
    final selected = selectedAnnotation;
    _annotationStrokeWidth = width;
    if (selected != null && selected.strokeWidth != width) {
      final updated = selected.withStrokeWidth(width);
      _selectedAnnotation = updated;
      _presentation.annotations.replaceMark(
        _annotationFrame!,
        selected,
        updated,
      );
    }
    _changed();
  }

  void setAnnotationTextSize(AnnotationTextSize size) {
    if (!canAnnotate || _laserEnabled || _spotlightEnabled) return;
    final selected = selectedAnnotation;
    if (selected?.tool == AnnotationTool.text) {
      if (selected!.textSize != size) {
        editAnnotation(
          selected,
          selected.withTextSize(size),
          snapshot.revision,
        );
      }
    } else if (_annotationTextSize != size) {
      _annotationTextSize = size;
      _changed();
    }
  }

  AnnotationTool get annotationTool => _annotationTool;
  SlideAnnotation? get visibleSelection {
    final store = _presentation.annotations;
    return store.replacementIndex != null
        ? store.previewFor(_annotationFrame)
        : selectedAnnotation;
  }

  String? get _annotationFrame => snapshot.annotationFrame;
  bool get canAnnotate =>
      !_disposed &&
      !_busy &&
      panel == PresenterPanel.live &&
      snapshot.status.isActive &&
      !snapshot.isBlack &&
      _annotationFrame != null;
  Listenable get annotationChanges => _presentation.annotations;
  List<SlideAnnotation> get committedAnnotations =>
      _presentation.annotations.marks(_annotationFrame);
  List<SlideAnnotation> get visibleAnnotations =>
      _presentation.annotations.visibleMarks(_annotationFrame);
  bool get hasAnnotations => canAnnotate && committedAnnotations.isNotEmpty;
  bool get canUndoAnnotation =>
      canAnnotate && _presentation.annotations.canUndo(_annotationFrame);
  bool get canRedoAnnotation =>
      canAnnotate && _presentation.annotations.canRedo(_annotationFrame);

  void selectAnnotationTool(AnnotationTool tool) {
    if (!canAnnotate) return;
    _presentation.annotations.cancelPreview();
    _laserEnabled = false;
    _spotlightEnabled = false;
    clearLaser();
    if (tool == AnnotationTool.eraser) {
      if (_annotationTool == AnnotationTool.eraser) {
        _annotationTool = _beforeEraser;
        _changed();
        return;
      }
      _beforeEraser = _annotationTool;
    }
    _annotationTool = tool;
    _selectedAnnotation = null;
    _changed();
  }

  void leaveAnnotationTool() => selectAnnotationTool(
    _annotationTool == AnnotationTool.eraser
        ? _beforeEraser
        : AnnotationTool.cursor,
  );

  bool get isWhiteboardOnly => snapshot.isWhiteboardOnly;
  bool get canToggleWhiteboard => canAnnotate && !isWhiteboardOnly;

  void openWhiteboard() {
    if (_disposed || _shuttingDown || _busy || changingSharing) return;
    _presentation.startWhiteboard(presentLocally: true);
    _error = null;
    _compatibilityIssue = null;
    _staticRetryPaths = null;
    showPanel(PresenterPanel.live);
  }

  void toggleWhiteboard() {
    if (canToggleWhiteboard) _presentation.toggleWhiteboard();
  }

  ClassroomSnapshot get classroom => _presentation.classroom.snapshot;
  List<SharedSnippet> get snippets => _presentation.classroom.snippets;
  ActivityTimer? get activityTimer => _presentation.classroom.timer;
  QuickPoll? get quickPoll => _presentation.classroom.poll;

  SharedSnippet? sendSnippet(String text) =>
      _presentation.classroom.sendSnippet(text);

  void removeSnippet(String id) => _presentation.classroom.removeSnippet(id);

  void clearSnippets() => _presentation.classroom.clearSnippets();

  void startActivityTimer({
    required Duration duration,
    String title = '',
    TimerDisplayMode displayMode = TimerDisplayMode.corner,
    bool soundEnabled = true,
  }) => _presentation.classroom.startTimer(
    duration: duration,
    title: title,
    displayMode: displayMode,
    soundEnabled: soundEnabled,
  );

  void toggleActivityTimerPause() => _presentation.classroom.toggleTimerPause();

  void addActivityTimerTime(Duration delta) =>
      _presentation.classroom.addTimerTime(delta);

  void setActivityTimerDisplayMode(TimerDisplayMode mode) =>
      _presentation.classroom.setTimerDisplayMode(mode);

  void setActivityTimerSoundEnabled(bool enabled) =>
      _presentation.classroom.setTimerSoundEnabled(enabled);

  void clearActivityTimer() => _presentation.classroom.clearTimer();

  void startQuickPoll(
    PollPreset preset, {
    String question = '',
    List<String>? customOptions,
    bool allowVoteChange = false,
    bool showResultsToStudents = true,
    bool showResultsOnProjection = false,
  }) => _presentation.classroom.startPoll(
    preset,
    question: question,
    customOptions: customOptions,
    allowVoteChange: allowVoteChange,
    showResultsToStudents: showResultsToStudents,
    showResultsOnProjection: showResultsOnProjection,
  );

  void togglePollProjection() => _presentation.classroom.togglePollProjection();

  void togglePollShowResultsToStudents() =>
      _presentation.classroom.togglePollShowResultsToStudents();

  void setPollProjection(bool visible) =>
      _presentation.classroom.setPollProjection(visible);

  void closeQuickPoll() => _presentation.classroom.closePoll();

  void reopenQuickPoll() => _presentation.classroom.reopenPoll();

  void resetQuickPollVotes() => _presentation.classroom.resetPollVotes();

  void relaunchQuickPoll(QuickPoll entry) =>
      _presentation.classroom.relaunchPoll(entry);

  void clearPollHistory() => _presentation.classroom.clearPollHistory();

  void clearQuickPoll() => _presentation.classroom.clearPoll();

  void setQuestionsEnabled(bool enabled) =>
      _presentation.classroom.setQuestionsEnabled(enabled);

  void toggleQuestionAnswered(String id) =>
      _presentation.classroom.toggleQuestionAnswered(id);

  void toggleQuestionProjected(String id) =>
      _presentation.classroom.toggleQuestionProjected(id);

  void clearProjectedQuestion() =>
      _presentation.classroom.clearProjectedQuestion();

  void removeQuestion(String id) => _presentation.classroom.removeQuestion(id);

  void clearAnsweredQuestions() =>
      _presentation.classroom.clearAnsweredQuestions();

  void clearQuestions() => _presentation.classroom.clearQuestions();

  void setHandsEnabled(bool enabled) =>
      _presentation.classroom.setHandsEnabled(enabled);

  void toggleHandCalled(String id) =>
      _presentation.classroom.toggleHandCalled(id);

  void lowerHand(String id) => _presentation.classroom.lowerHand(id);

  void lowerAllHands() => _presentation.classroom.lowerAllHands();

  bool _interactionSoundEnabled = true;
  bool get interactionSoundEnabled => _interactionSoundEnabled;
  ClassroomInteractionAlert? _interactionAlert;
  ClassroomInteractionAlert? get interactionAlert => _interactionAlert;
  Timer? _interactionAlertTimer;
  int _nextAlertId = 0;
  int _lastInteractionSoundMs = 0;

  void toggleInteractionSound() {
    _interactionSoundEnabled = !_interactionSoundEnabled;
    _changed();
  }

  void dismissInteractionAlert() {
    _interactionAlertTimer?.cancel();
    _interactionAlertTimer = null;
    if (_interactionAlert != null) {
      _interactionAlert = null;
      _changed();
    }
  }

  void _showInteractionAlert(ClassroomInteractionAlert alert) {
    if (_disposed) return;
    _interactionAlert = alert;
    _interactionAlertTimer?.cancel();
    _interactionAlertTimer = Timer(const Duration(seconds: 6), () {
      if (_disposed) return;
      if (_interactionAlert?.id == alert.id) {
        _interactionAlert = null;
        _changed();
      }
    });
    if (_interactionSoundEnabled) {
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - _lastInteractionSoundMs >= 2500) {
        _lastInteractionSoundMs = now;
        playPresenterSoftChime(
          alert.kind == ClassroomAlertKind.handRaised
              ? PresenterSoundKind.handRaised
              : PresenterSoundKind.question,
        );
      }
    }
    _changed();
  }

  void _handleQuestionSubmitted(AudienceQuestion question) {
    final slideSuffix = question.slideNumber != null
        ? ' · Slide ${question.slideNumber}'
        : '';
    _showInteractionAlert(
      ClassroomInteractionAlert(
        id: ++_nextAlertId,
        kind: ClassroomAlertKind.question,
        title: 'Nova dúvida$slideSuffix',
        subtitle: question.text,
      ),
    );
  }

  void _handleHandRaised(RaisedHand hand) {
    final total = _presentation.classroom.raisedHands.length;
    _showInteractionAlert(
      ClassroomInteractionAlert(
        id: ++_nextAlertId,
        kind: ClassroomAlertKind.handRaised,
        title: '${hand.displayName} levantou a mão',
        subtitle: total == 1 ? '1 aluno aguardando' : '$total alunos na fila',
      ),
    );
  }

  void _playTimerFinishedSound() {
    playPresenterSoftChime(PresenterSoundKind.timerFinished);
  }

  ({
    SlideFrame? image,
    WhiteboardImagePlacement placement,
    List<SlideAnnotation> marks,
  })
  whiteboardPagePreview(int page) {
    final content = _presentation.whiteboardPageContent(page);
    return (
      image: content.image,
      placement: content.placement,
      marks: _presentation.annotations.marks(whiteboardFrameFor(page)),
    );
  }

  void addWhiteboardPage() {
    if (canAnnotate) _presentation.addWhiteboardPage();
  }

  void selectWhiteboardPage(int page) {
    if (canAnnotate) _presentation.selectWhiteboardPage(page);
  }

  void nextWhiteboardPage() {
    if (canAnnotate) _presentation.nextWhiteboardPage();
  }

  void previousWhiteboardPage() {
    if (canAnnotate) _presentation.previousWhiteboardPage();
  }

  void setWhiteboardBackground(WhiteboardBackground background) {
    var colorChanged = false;
    if (background == WhiteboardBackground.dark &&
        _annotationColor == AnnotationColor.black) {
      _annotationColor = AnnotationColor.white;
      colorChanged = true;
    } else if (background != WhiteboardBackground.dark &&
        _annotationColor == AnnotationColor.white) {
      _annotationColor = AnnotationColor.black;
      colorChanged = true;
    }
    _presentation.setWhiteboardBackground(background);
    if (colorChanged) _changed();
  }

  WhiteboardImagePlacement get whiteboardImagePlacement =>
      snapshot.whiteboardImagePlacement;

  void setWhiteboardImagePlacement(WhiteboardImagePlacement placement) {
    if (canAnnotate) _presentation.setWhiteboardImagePlacement(placement);
  }

  void zoomWhiteboardImage(double delta) {
    if (!canAnnotate || snapshot.whiteboardImage == null) return;
    _presentation.setWhiteboardImagePlacement(
      whiteboardImagePlacement.copyWith(
        scale: (whiteboardImagePlacement.scale + delta).clamp(0.15, 1.0),
      ),
    );
  }

  void resetWhiteboardImagePlacement() {
    if (!canAnnotate || snapshot.whiteboardImage == null) return;
    _presentation.setWhiteboardImagePlacement(const WhiteboardImagePlacement());
  }

  void clearWhiteboardImage() {
    if (canAnnotate) _presentation.clearWhiteboardImage();
  }

  Future<void> pasteClipboardImage() async {
    if (!canAnnotate || _clipboardImageService == null) return;
    try {
      final bytes = await _clipboardImageService.readImageBytes();
      if (_disposed || _shuttingDown) return;
      if (bytes == null || bytes.isEmpty) {
        _error = 'Nenhuma imagem encontrada na área de transferência.';
        _changed();
        return;
      }
      if (snapshot.isWhiteboard) {
        await _presentation.pasteImageToWhiteboard(bytes);
        if (!_disposed &&
            snapshot.isWhiteboard &&
            snapshot.whiteboardImage != null) {
          selectAnnotationTool(AnnotationTool.cursor);
        }
      } else {
        await _presentation.insertPastedSlide(bytes);
      }
    } catch (error) {
      if (_disposed || _shuttingDown) return;
      _error = error is AppException
          ? error.message
          : 'Não foi possível colar a imagem da área de transferência.';
      _changed();
    }
  }

  bool get keepAnnotationsAcrossSteps => snapshot.keepAnnotationsAcrossSteps;

  void setKeepAnnotationsAcrossSteps(bool value) =>
      _presentation.setKeepAnnotationsAcrossSteps(value);

  void deleteSelectedAnnotation() {
    final selected = selectedAnnotation;
    if (!canAnnotate || selected == null) return;
    _selectedAnnotation = null;
    _presentation.annotations.erase(_annotationFrame!, {selected});
    _changed();
  }

  void editAnnotation(
    SlideAnnotation original,
    SlideAnnotation updated,
    int revision, {
    bool preview = false,
  }) {
    if (!_acceptAnnotation(revision) ||
        !identical(original, selectedAnnotation) ||
        _laserEnabled ||
        _spotlightEnabled) {
      return;
    }
    if (preview) {
      _presentation.annotations.preview(
        _annotationFrame!,
        updated,
        replacing: original,
      );
    } else {
      _selectedAnnotation = updated;
      _presentation.annotations.replaceMark(
        _annotationFrame!,
        original,
        updated,
      );
      _changed();
    }
  }

  bool _acceptAnnotation(int revision) =>
      canAnnotate && revision == snapshot.revision;

  void previewAnnotation(SlideAnnotation mark, int revision) {
    if (_acceptAnnotation(revision)) {
      _presentation.annotations.preview(_annotationFrame!, mark);
    }
  }

  void cancelAnnotation(int revision) {
    if (_acceptAnnotation(revision)) _presentation.annotations.cancelPreview();
  }

  void commitAnnotation(SlideAnnotation mark, int revision) {
    if (!_acceptAnnotation(revision)) return;
    _presentation.annotations.add(_annotationFrame!, mark);
  }

  void eraseAnnotations(Set<SlideAnnotation> marks, int revision) {
    if (_acceptAnnotation(revision)) {
      _presentation.annotations.erase(_annotationFrame!, marks);
    }
  }

  void undoAnnotation() {
    if (canUndoAnnotation) _presentation.annotations.undo(_annotationFrame!);
  }

  void redoAnnotation() {
    if (canRedoAnnotation) _presentation.annotations.redo(_annotationFrame!);
  }

  void clearAnnotations() {
    if (hasAnnotations) _presentation.annotations.clear(_annotationFrame!);
  }

  LaserPoint? _hoverPoint;
  int? _hoverRevision;

  LaserSettings get laserSettings => _laserSettings;
  LaserShortcut get laserShortcut => _laserSettings.shortcut;
  bool get laserEnabled => _laserEnabled;
  bool get spotlightEnabled => _spotlightEnabled;
  ValueListenable<LaserMark?> get laser => _presentation.laser;
  bool get canUseLaser =>
      _panel == PresenterPanel.live &&
      snapshot.status.isActive &&
      !snapshot.isBlack;

  LaserAppearance get _spotlightAppearance => (
    shape: LaserShape.spotlight,
    color: _laserSettings.appearance.color,
    size: _laserSettings.appearance.size,
  );

  void moveLaser(LaserPoint? point, int revision, bool tracing) {
    if (_disposed || !canUseLaser || revision != snapshot.revision) return;
    _hoverPoint = point;
    _hoverRevision = revision;
    if (_spotlightEnabled) {
      _presentation.setLaser(
        point,
        appearance: _spotlightAppearance,
        tracing: tracing,
      );
    } else if (_laserEnabled) {
      _presentation.setLaser(
        point,
        appearance: _laserSettings.appearance,
        tracing: tracing,
      );
    }
  }

  void clearLaser() {
    if (_disposed) return;
    _hoverPoint = null;
    _hoverRevision = null;
    _presentation.setLaser(null);
  }

  void toggleLaser() {
    if (!canUseLaser) return;
    _laserEnabled = !_laserEnabled;
    if (_laserEnabled) {
      _spotlightEnabled = false;
      _annotationTool = AnnotationTool.cursor;
      _selectedAnnotation = null;
      _presentation.annotations.cancelPreview();
    }
    _presentation.setLaser(
      _laserEnabled && _hoverRevision == snapshot.revision ? _hoverPoint : null,
      appearance: _laserSettings.appearance,
    );
    _changed();
  }

  void toggleSpotlight() {
    if (!canUseLaser) return;
    _spotlightEnabled = !_spotlightEnabled;
    if (_spotlightEnabled) {
      _laserEnabled = false;
      _annotationTool = AnnotationTool.cursor;
      _selectedAnnotation = null;
      _presentation.annotations.cancelPreview();
    }
    _presentation.setLaser(
      _spotlightEnabled && _hoverRevision == snapshot.revision
          ? _hoverPoint
          : null,
      appearance: _spotlightAppearance,
    );
    _changed();
  }

  Future<void> _loadLaserSettings() async {
    try {
      final settings = await _laserPreferences?.load();
      if (_disposed || settings == null) return;
      _laserSettings = settings;
      _remoteSharing?.notifyRemoteStateChanged();
      _changed();
    } catch (error) {
      debugPrint('Não foi possível ler as configurações do laser: $error');
    }
  }

  Future<bool> saveLaserSettings(LaserSettings settings) async {
    try {
      await _loadingLaserSettings;
      await _laserPreferences?.save(settings);
      if (_disposed) return false;
      _laserSettings = settings;
      _remoteSharing?.notifyRemoteStateChanged();
      _changed();
      return true;
    } catch (error) {
      debugPrint('Não foi possível salvar as configurações do laser: $error');
      return false;
    }
  }

  List<ProjectionMonitor> get monitors => _projection.monitors;
  String? get selectedMonitorId => _projection.selectedMonitorId;
  bool get projectionOpen => _projection.isOpen;
  bool get projectionBusy => _projection.busy;
  String? get projectionWarning => _projection.warning;
  ProjectionInvitationMode _projectionInvitationMode =
      ProjectionInvitationMode.off;
  ProjectionInvitationMode get projectionInvitationMode =>
      _projectionInvitationMode;
  bool get projectionInvitationVisible =>
      _projectionInvitationMode != ProjectionInvitationMode.off;
  bool get canProjectInvitation =>
      projectionOpen && isSharing && !changingSharing && url != null;
  Future<void> refreshMonitors() => _projection.refreshMonitors();
  Future<void> selectMonitor(String id) async {
    await _projection.selectMonitor(id);
  }

  Future<void> openProjection() async {
    await _projection.open();
  }

  Future<void> closeProjection() async {
    await _projection.close();
  }

  PresenterPanel _panel = PresenterPanel.home;
  bool _busy = false;
  bool _choosing = false;
  bool _starting = false;
  bool _stopping = false;
  bool _disposed = false;
  bool _shuttingDown = false;
  Future<void>? _sharingOperation;
  bool _cancelled = false;
  ImportProgress _progress = const ImportProgress(0, 0);
  String? _importNotice;
  String? get importNotice => _importNotice;

  void dismissImportNotice() {
    _importNotice = null;
    _changed();
  }

  String? _error;
  UnsupportedPptxEffects? _compatibilityIssue;
  List<String>? _staticRetryPaths;
  List<PptxCompatibilityIssue> get compatibilityIssues =>
      _compatibilityIssue?.issues ?? const [];
  void dismissCompatibility() {
    _compatibilityIssue = null;
    _staticRetryPaths = null;
    _changed();
  }

  Future<void> importStaticVersion() async {
    final paths = _staticRetryPaths;
    if (paths != null) {
      await _import(false, paths, mode: PptxImportMode.staticSlides);
    }
  }

  PresenterPanel get panel => _panel;
  LessonClock get lessonClock => _presentation.classroom.lessonClock;
  bool get hasLessonAnnotations =>
      _presentation.annotations.annotatedFrames.any(
        (frame) => _presentation.annotations.marks(frame).isNotEmpty,
      ) ||
      snapshot.whiteboardPageCount > 1 ||
      _presentation.hasWhiteboardImages;

  Iterable<
    ({
      String name,
      SlideFrame? frame,
      WhiteboardBackground? background,
      WhiteboardImagePlacement placement,
      List<SlideAnnotation> marks,
    })
  >
  lessonExportPages() sync* {
    final current = snapshot;
    final deck = current.presentation;
    if (deck == null || !current.status.isActive) return;
    final store = _presentation.annotations;
    for (final (index, slide) in deck.slides.indexed) {
      if (slide.hidden) continue;
      for (final (step, frame) in slide.frames.indexed) {
        yield (
          name:
              'Slide ${index + 1}${slide.frames.length == 1 ? '' : ' - Etapa ${step + 1}'}',
          frame: frame,
          background: null,
          placement: const WhiteboardImagePlacement(),
          marks: store.marks(current.annotationFrameFor(index, step)),
        );
      }
    }
    if (current.isWhiteboard ||
        hasLessonAnnotations &&
            (current.whiteboardPageCount > 1 ||
                _presentation.hasWhiteboardImages ||
                store.annotatedFrames.any(isWhiteboardFrame))) {
      for (var page = 0; page < current.whiteboardPageCount; page++) {
        final content = _presentation.whiteboardPageContent(page);
        yield (
          name: 'Quadro - Página ${page + 1}',
          frame: content.image,
          background: current.whiteboardBackground,
          placement: content.placement,
          marks: store.marks(whiteboardFrameFor(page)),
        );
      }
    }
  }

  bool get busy => _busy;
  bool get starting => _starting;
  bool get changingSharing => _starting || _stopping;
  ImportProgress get progress => _progress;
  String? get error => _error;
  String? get warning => _sharing.warning;
  PresentationSnapshot get snapshot => _presentation.snapshot;
  Presentation? get presentation => snapshot.presentation;
  bool get isRunning => _sharing.isRunning;
  bool get showsAudienceEnding =>
      isRunning &&
      _presentation.audienceSnapshot.status == PresentationStatus.ended;
  bool get panelDark => _appearance?.panelDark.value ?? false;
  bool get canChangePanelDark => _appearance != null;

  Future<void> setPanelDark(bool dark) async {
    try {
      await _appearance?.selectPanelDark(dark);
    } catch (_) {
      _error = 'Não foi possível salvar o modo sala escura.';
    }
    _changed();
  }

  bool get isSharing =>
      isRunning && snapshot.status == PresentationStatus.presenting;
  int get connections => _sharing.connections;
  String? get url => _sharing.url;
  SharingRepositoryImpl? get _remoteSharing =>
      _sharing is SharingRepositoryImpl ? _sharing : null;
  bool get remoteEnabled => _remoteSharing?.remoteEnabled ?? false;
  String? get remoteToken => _remoteSharing?.remoteToken;
  String? get remoteUrl {
    final token = _remoteSharing?.remoteToken;
    final base = _sharing.url;
    if (_remoteSharing?.remoteEnabled != true || base == null) return null;
    return token != null ? '${base}remote?token=$token' : '${base}remote';
  }

  void disableRemote() {
    _remoteSharing?.disableRemote();
    _changed();
  }

  void regenerateRemoteToken() {
    _remoteSharing?.regenerateRemoteToken();
    _changed();
  }

  Future<void> enableRemote() async {
    if (!snapshot.status.isActive || changingSharing) return;
    _starting = true;
    _changed();
    return _sharingOperation = _enableRemote();
  }

  Future<void> _enableRemote() async {
    try {
      final result = await _sharing.start();
      if (_disposed || _shuttingDown) return;
      final error = result.exceptionOrNull();
      if (error != null) {
        _error = error.toString();
        return;
      }
      _remoteSharing?.enableRemote();
    } finally {
      _starting = false;
      _changed();
    }
  }

  int get port => _sharing.port;
  List<NetworkAddress> get addresses => _sharing.addresses;
  String? get address => _sharing.address;
  AnnotationTool? _beforeWhiteboard;
  bool _laserBeforeWhiteboard = false;
  AnnotationTool _eraserReturnBeforeWhiteboard = AnnotationTool.cursor;
  void _changed() {
    if (_disposed) return;
    if (snapshot.isWhiteboard && _beforeWhiteboard == null) {
      _beforeWhiteboard = _annotationTool;
      _eraserReturnBeforeWhiteboard = _beforeEraser;
      _laserBeforeWhiteboard = _laserEnabled;
      _annotationTool = AnnotationTool.pen;
      _laserEnabled = false;
      _spotlightEnabled = false;
      _selectedAnnotation = null;
    } else if (!snapshot.isWhiteboard && _beforeWhiteboard != null) {
      _annotationTool = _beforeWhiteboard!;
      _beforeEraser = _eraserReturnBeforeWhiteboard;
      _laserEnabled = _laserBeforeWhiteboard && canUseLaser;
      _beforeWhiteboard = null;
      _selectedAnnotation = null;
    }
    if (_selectedAnnotation != null) _selectedAnnotation = selectedAnnotation;
    _remoteSharing?.notifyRemoteStateChanged();
    notifyListeners();
  }

  void _sharingChanged() {
    _updateProjectionInvitation();
    _updateInvitationWindow();
    _remoteSharing?.notifyRemoteStateChanged();
    _changed();
  }

  void _updateInvitationWindow() {
    final service = _invitationWindow;
    if (service == null) return;
    unawaited(
      service.update(isSharing ? url : null).catchError((Object error) {
        debugPrint('Não foi possível atualizar a janela do QR Code: $error');
      }),
    );
  }

  void _projectionChanged() {
    _updateProjectionInvitation();
    _remoteSharing?.notifyRemoteStateChanged();
    _changed();
  }

  void _updateProjectionInvitation() {
    final address = url;
    if (!projectionOpen || !isSharing || address == null) {
      _projectionInvitationMode = ProjectionInvitationMode.off;
    }
    _projection.setInvitation(mode: _projectionInvitationMode, url: address);
    _remoteSharing?.notifyRemoteStateChanged();
  }

  Future<void> initialize({List<String> initialPaths = const []}) async {
    await Future.wait([
      _sharing.refreshAddresses(),
      _projection.initialize(),
      _loadingLaserSettings ??= _loadLaserSettings(),
      _loadingAudiencePreferences ??= _loadAudiencePreferences(),
      _loadingAudienceDownloadPreference ??= _loadAudienceDownloadPreference(),
      _loadingRecents ??= _loadRecents(),
    ]);
    if (_disposed || _shuttingDown || initialPaths.isEmpty) return;
    final missing = <String>[];
    for (final path in initialPaths) {
      if (!await File(path).exists()) {
        missing.add(path);
      }
    }
    if (_disposed || _shuttingDown) return;
    if (missing.isNotEmpty) {
      _error = missing.length == 1
          ? 'Arquivo não encontrado: ${missing.first}'
          : 'Arquivos não encontrados: ${missing.join(', ')}';
      _changed();
      return;
    }
    await importPaths(initialPaths);
  }

  void showPanel(PresenterPanel value) {
    if (value != PresenterPanel.live) {
      _laserEnabled = false;
      _spotlightEnabled = false;
      clearLaser();
      _annotationTool = AnnotationTool.cursor;
      _presentation.annotations.cancelPreview();
    }
    _panel = value;
    _changed();
  }

  void closeSharingPanel() {
    if (_panel == PresenterPanel.sharing) showPanel(PresenterPanel.live);
  }

  void setProjectionInvitationMode(ProjectionInvitationMode mode) {
    if (!canProjectInvitation || _projectionInvitationMode == mode) return;
    _projectionInvitationMode = mode;
    _updateProjectionInvitation();
    _changed();
  }

  void toggleProjectionInvitation() {
    if (!canProjectInvitation) return;
    _projectionInvitationMode =
        _projectionInvitationMode == ProjectionInvitationMode.off
        ? ProjectionInvitationMode.corner
        : ProjectionInvitationMode.off;
    _updateProjectionInvitation();
    _changed();
  }

  void toggleFullscreenProjectionInvitation() {
    if (!canProjectInvitation) return;
    _projectionInvitationMode =
        _projectionInvitationMode == ProjectionInvitationMode.fullscreen
        ? ProjectionInvitationMode.off
        : ProjectionInvitationMode.fullscreen;
    _updateProjectionInvitation();
    _changed();
  }

  bool get canOpenInvitationWindow =>
      _invitationWindow != null && isSharing && !changingSharing && url != null;

  Future<void> openInvitationWindow() async {
    if (_disposed || _shuttingDown || !canOpenInvitationWindow) return;
    try {
      await _invitationWindow!.show(url!);
    } catch (error) {
      if (_disposed || _shuttingDown) return;
      debugPrint('Não foi possível abrir a janela do QR Code: $error');
      _error = error is AppException
          ? error.message
          : 'Não foi possível abrir a janela do QR Code. Tente novamente.';
      _changed();
    }
  }

  void clearError() {
    _error = null;
    _changed();
  }

  void selectAddress(String value) => _sharing.selectAddress(value);
  Future<void> refreshNetwork() => _sharing.refreshAddresses();

  bool get _canImport =>
      !_disposed &&
      !_shuttingDown &&
      !_busy &&
      !changingSharing &&
      (_panel == PresenterPanel.home ||
          _panel == PresenterPanel.live ||
          _panel == PresenterPanel.sharing);

  bool get canChooseFiles => _canImport && !_choosing;

  Future<void> chooseFiles({Future<bool> Function()? confirmReplace}) async {
    if (!canChooseFiles) return;
    _choosing = true;
    _changed();
    try {
      final result = await _presentation.chooseFiles();
      if (_disposed) return;
      final paths = result.getOrNull();
      if (paths == null) {
        _error = result.exceptionOrNull()?.toString();
        _changed();
        return;
      }
      if (paths.isEmpty) return;
      if (hasLessonAnnotations &&
          confirmReplace != null &&
          !await confirmReplace()) {
        return;
      }
      await importPaths(paths);
    } finally {
      _choosing = false;
      _changed();
    }
  }

  Future<void> importPaths(List<String> paths) => _import(false, paths);
  Future<void> demo() => _import(true, []);

  Future<void> openRecent(RecentPresentation entry) =>
      _import(false, entry.paths, recent: entry);
  Future<void> _import(
    bool demo,
    List<String> paths, {
    PptxImportMode mode = PptxImportMode.preserveSteps,
    RecentPresentation? recent,
  }) async {
    if (!_canImport) return;
    _busy = true;
    _cancelled = false;
    _error = null;
    _compatibilityIssue = null;
    _staticRetryPaths = null;
    _progress = const ImportProgress(0, 0);
    _importNotice = null;
    String? notice;
    void onProgress(ImportProgress progress) {
      notice = progress.notice ?? notice;
      _onProgress(progress);
    }

    _changed();
    try {
      if (recent != null) {
        final missing = await _recentPresentations?.firstMissingPath(recent);
        if (_disposed || _cancelled) return;
        if (missing != null) {
          _error =
              'Arquivo não encontrado: $missing. Abra o arquivo no novo local '
              'ou remova a entrada em Arquivos recentes.';
          return;
        }
      }
      final result = await (demo
          ? _presentation.loadDemo(onProgress, presentLocally: true)
          : _presentation.importFiles(
              paths,
              onProgress,
              mode: mode,
              presentLocally: true,
            ));
      if (_disposed) return;
      result.fold(
        (deck) {
          _importNotice = notice;
          _annotationTool = AnnotationTool.cursor;
          showPanel(PresenterPanel.live);
        },
        (error) {
          if (_cancelled) return;
          if (error is UnsupportedPptxEffects) {
            _compatibilityIssue = error;
            _staticRetryPaths = List.unmodifiable(paths);
          } else {
            _error = error.toString();
          }
        },
      );
      final deck = result.getOrNull();
      if (!demo && deck != null) {
        await (_loadingRecents ??= _loadRecents());
        if (!_disposed) _rememberRecent(deck.title, paths);
      }
    } on Exception catch (error) {
      if (!_cancelled) _error = error.toString();
    } finally {
      _busy = false;
      _changed();
    }
  }

  void _onProgress(ImportProgress value) {
    _progress = value;
    _changed();
  }

  void cancel() {
    _cancelled = true;
    _presentation.cancelImport();
  }

  void selectSlide(int index) => _presentation.selectSlide(index);
  void previous() => _presentation.previous();
  void next() => _presentation.next();
  void openReorder() {
    if (_panel == PresenterPanel.live &&
        snapshot.status == PresentationStatus.local &&
        !_busy &&
        !changingSharing &&
        (presentation?.slides.isNotEmpty ?? false)) {
      showPanel(PresenterPanel.reorder);
    }
  }

  void closeReorder() {
    if (_panel == PresenterPanel.reorder) showPanel(PresenterPanel.live);
  }

  void reorder(int from, int to) {
    if (_panel == PresenterPanel.reorder) _presentation.reorder(from, to);
  }

  void toggleSlideHidden(int index) {
    if (_panel == PresenterPanel.reorder) {
      _presentation.toggleSlideHidden(index);
    }
  }

  Future<void> insertBlankSlide(int afterIndex) async {
    if (_panel == PresenterPanel.reorder) {
      await _presentation.insertBlankSlide(afterIndex);
    }
  }

  bool get canRemoveCurrentSlide =>
      canAnnotate &&
      !snapshot.isWhiteboard &&
      (snapshot.currentSlide?.removable ?? false) &&
      (presentation?.slides.length ?? 0) > 1;

  void removeSlide(int index) {
    if (_panel == PresenterPanel.live || _panel == PresenterPanel.reorder) {
      _presentation.removeSlide(index);
    }
  }

  void removeCurrentSlide() {
    if (canRemoveCurrentSlide) {
      _presentation.removeSlide(snapshot.slideIndex);
    }
  }

  void toggleBlack() => _presentation.toggleBlack();
  Future<void> _loadAudiencePreferences() async {
    try {
      final mode = await _audiencePreferences?.load();
      if (!_disposed && !_audiencePreferenceChanged && mode != null) {
        _presentation.setNavigation(mode);
      }
    } catch (error) {
      debugPrint('Não foi possível ler a configuração de navegação: $error');
    }
  }

  void setAudienceNavigation(AudienceNavigation mode) {
    _audiencePreferenceChanged = true;
    _presentation.setNavigation(mode);
    _savingAudiencePreferences = _savingAudiencePreferences.then((_) async {
      try {
        await _audiencePreferences?.save(mode);
      } catch (error) {
        if (!_disposed) {
          _error = 'Não foi possível salvar a configuração de navegação.';
          _changed();
        }
      }
    });
  }

  Future<void> _loadAudienceDownloadPreference() async {
    try {
      final allow = await _audienceDownloadPreference?.load();
      if (!_disposed && !_downloadPreferenceChanged && allow != null) {
        _presentation.setAllowSlideDownload(allow);
      }
    } catch (error) {
      debugPrint(
        'Não foi possível ler a configuração de download dos alunos: $error',
      );
    }
  }

  bool get allowSlideDownload => snapshot.allowSlideDownload;

  void setAllowSlideDownload(bool allow) {
    _downloadPreferenceChanged = true;
    _presentation.setAllowSlideDownload(allow);
    _savingAudienceDownloadPreference = _savingAudienceDownloadPreference.then((
      _,
    ) async {
      try {
        await _audienceDownloadPreference?.save(allow);
      } catch (error) {
        if (!_disposed) {
          _error =
              'Não foi possível salvar a configuração de download dos alunos.';
          _changed();
        }
      }
    });
  }

  Future<void> openForAudience() {
    if (_disposed ||
        _shuttingDown ||
        _starting ||
        _stopping ||
        _busy ||
        _panel != PresenterPanel.live ||
        snapshot.status != PresentationStatus.local) {
      return Future.value();
    }
    _starting = true;
    _error = null;
    _changed();
    return _sharingOperation = _startSharing();
  }

  Future<void> _startSharing() async {
    try {
      final result = await _sharing.start();
      if (_disposed || _shuttingDown) return;
      final error = result.exceptionOrNull();
      if (error != null) {
        _error = error.toString();
        return;
      }
      _presentation.shareCurrentPosition();
      if (projectionOpen) {
        _projectionInvitationMode = ProjectionInvitationMode.fullscreen;
        _updateProjectionInvitation();
      } else {
        showPanel(PresenterPanel.sharing);
      }
    } finally {
      _starting = false;
      _changed();
    }
  }

  void end() {
    if (_busy || changingSharing || !snapshot.status.isActive) return;
    final closeLocalServer =
        isRunning &&
        _presentation.audienceSnapshot.status == PresentationStatus.waiting &&
        snapshot.status == PresentationStatus.local;
    _laserEnabled = false;
    _importNotice = null;
    _spotlightEnabled = false;
    clearLaser();
    _presentation.end();
    _updateProjectionInvitation();
    _updateInvitationWindow();
    showPanel(PresenterPanel.home);
    if (closeLocalServer) {
      _stopping = true;
      _changed();
      _sharingOperation = _stopSharing();
    }
  }

  Future<void> stopSharing() {
    if (_disposed || _shuttingDown || changingSharing) return Future.value();
    _stopping = true;
    _changed();
    return _sharingOperation = _stopSharing();
  }

  Future<void> _stopSharing() async {
    try {
      final keepRemote = _remoteSharing?.remoteEnabled == true;
      final result = keepRemote ? null : await _sharing.stop();
      if (_disposed || _shuttingDown) return;
      if (keepRemote) {
        _presentation.returnToLocal();
        _updateProjectionInvitation();
        _updateInvitationWindow();
        closeSharingPanel();
        return;
      }
      result!.fold((_) {
        _presentation.returnToLocal();
        _updateProjectionInvitation();
        _updateInvitationWindow();
        closeSharingPanel();
      }, (error) => _error = error.toString());
    } finally {
      _stopping = false;
      _changed();
    }
  }

  Future<void> shutdown() async {
    _shuttingDown = true;
    if (_busy) cancel();
    await _sharingOperation;
    await _invitationWindow?.shutdown();
    await _projection.shutdown();
    dispose();
    await _savingRecents;
    await _savingAudiencePreferences;
    await _savingAudienceDownloadPreference;
    await _sharing.close();
    await _presentation.close();
  }

  @override
  void dispose() {
    _disposed = true;
    _interactionAlertTimer?.cancel();
    _interactionAlertTimer = null;
    _presentation.removeListener(_changed);
    _presentation.classroom.removeListener(_changed);
    _presentation.classroom.onTimerFinished = null;
    _presentation.classroom.onQuestionSubmitted = null;
    _presentation.classroom.onHandRaised = null;
    _sharing.removeListener(_sharingChanged);
    _projection.removeListener(_projectionChanged);
    _projection.onToggleInvitation = null;
    super.dispose();
  }
}

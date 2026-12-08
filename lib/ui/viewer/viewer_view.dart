import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:web/web.dart' as web;

import '../widgets/brand.dart';
import 'viewer_view_model.dart';
import 'widgets/viewer_classroom_sound.dart';
import 'widgets/viewer_connection_notice.dart';
import 'widgets/viewer_interaction_widgets.dart';
import 'widgets/viewer_message.dart';
import 'widgets/viewer_poll_overlay.dart';
import 'widgets/viewer_slide_area.dart';
import 'widgets/viewer_slide_picker.dart';
import 'widgets/viewer_snippet_overlay.dart';
import 'widgets/viewer_timer_overlay.dart';

class ViewerView extends StatefulWidget {
  const ViewerView({super.key, required this.viewModel});
  final ViewerViewModel viewModel;
  @override
  State<ViewerView> createState() => _ViewerViewState();
}

class _ViewerViewState extends State<ViewerView> {
  bool _fullscreen = false;
  bool _changingFullscreen = false;
  web.ScreenOrientation? _orientationLock;
  web.WakeLockSentinel? _screenLock;
  bool _wantsScreenLock = false;
  int _screenLockGeneration = 0;
  late final StreamSubscription<web.Event> _visibilitySubscription;
  bool get _touchScreen =>
      web.window.navigator.maxTouchPoints > 0 &&
      web.window.matchMedia('(pointer: coarse)').matches;
  StreamSubscription<web.Event>? _fullscreenSubscription;
  StreamSubscription<web.Event>? _webkitSubscription;
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleFullscreenShortcut);
    widget.viewModel.addListener(_syncScreenLock);
    _visibilitySubscription = const web.EventStreamProvider<web.Event>(
      'visibilitychange',
    ).forTarget(web.document).listen((_) => _syncScreenLock());
    _syncScreenLock();
    widget.viewModel.connect();
    void updateFullscreen(web.Event _) {
      final fullscreen = web.document.fullscreenElement != null;
      if (!fullscreen) _releaseOrientation();
      if (mounted && _fullscreen != fullscreen) {
        setState(() => _fullscreen = fullscreen);
      }
    }

    _fullscreenSubscription = const web.EventStreamProvider<web.Event>(
      'fullscreenchange',
    ).forTarget(web.document).listen(updateFullscreen);
    _webkitSubscription = const web.EventStreamProvider<web.Event>(
      'webkitfullscreenchange',
    ).forTarget(web.document).listen(updateFullscreen);
  }

  @override
  void didUpdateWidget(ViewerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewModel != widget.viewModel) {
      oldWidget.viewModel.removeListener(_syncScreenLock);
      widget.viewModel.addListener(_syncScreenLock);
      _syncScreenLock();
    }
  }

  void _syncScreenLock() {
    _setScreenLockWanted(
      widget.viewModel.snapshot?.status == 'presenting' &&
          web.document.visibilityState == 'visible',
    );
  }

  void _setScreenLockWanted(bool wanted) {
    if (wanted == _wantsScreenLock) return;
    _wantsScreenLock = wanted;
    final generation = ++_screenLockGeneration;
    if (wanted) {
      unawaited(_requestScreenLock(generation));
    } else {
      final lock = _screenLock;
      _screenLock = null;
      if (lock != null) unawaited(_releaseScreenLock(lock));
    }
  }

  Future<void> _requestScreenLock(int generation) async {
    final navigator = web.window.navigator;
    if (!navigator.has('wakeLock')) return;
    try {
      final lock = await navigator.wakeLock.request('screen').toDart;
      // Visibility or presentation state can change before the request resolves.
      if (generation == _screenLockGeneration) {
        _screenLock = lock;
      } else {
        await _releaseScreenLock(lock);
      }
    } catch (_) {
      // The browser can deny a wake lock, for example in power-saving mode.
    }
  }

  Future<void> _releaseScreenLock(web.WakeLockSentinel lock) async {
    try {
      await lock.release().toDart;
    } catch (_) {
      // The browser manages the lock when the document becomes inactive.
    }
  }

  bool _handleFullscreenShortcut(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.keyF ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed ||
        widget.viewModel.snapshot?.status != 'presenting' ||
        FocusManager.instance.primaryFocus?.context?.widget is EditableText) {
      return false;
    }
    unawaited(_toggleFullscreen());
    return true;
  }

  Future<void> _toggleFullscreen() async {
    if (_changingFullscreen) return;
    _changingFullscreen = true;
    final touchScreen = _touchScreen;
    try {
      if (web.document.fullscreenElement != null) {
        await web.document.exitFullscreen().toDart;
      } else {
        await web.document.documentElement?.requestFullscreen().toDart;
        if (touchScreen && web.document.fullscreenElement != null && mounted) {
          await _lockLandscape();
        }
      }
    } catch (_) {
      _showFullscreenMessage(
        touchScreen && web.document.fullscreenElement == null
            ? 'Vire o celular para ver os slides na horizontal.'
            : 'Não foi possível alternar o modo de tela cheia.',
      );
    } finally {
      _changingFullscreen = false;
    }
  }

  Future<void> _lockLandscape() async {
    try {
      final orientation = web.window.screen.orientation;
      await orientation.lock('landscape').toDart;
      _orientationLock = orientation;
      if (!mounted || web.document.fullscreenElement == null) {
        _releaseOrientation();
      }
    } catch (_) {
      if (mounted &&
          web.document.fullscreenElement != null &&
          MediaQuery.orientationOf(context) == Orientation.portrait) {
        _showFullscreenMessage(
          'Vire o celular para ver os slides na horizontal.',
        );
      }
    }
  }

  void _releaseOrientation() {
    final orientation = _orientationLock;
    _orientationLock = null;
    try {
      orientation?.unlock();
    } catch (_) {
      // The browser can release the lock itself when fullscreen ends.
    }
  }

  void _showFullscreenMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _chooseSlide() async {
    final vm = widget.viewModel;
    final index = await showDialog<int>(
      context: context,
      builder: (_) => ViewerSlidePicker(viewModel: vm),
    );
    if (mounted && index != null) vm.selectSlide(index);
  }

  void _openExternalUrl(String url) {
    web.window.open(url, '_blank', 'noopener,noreferrer');
  }

  Future<void> _openSnippetHistory() async {
    final vm = widget.viewModel;
    vm.markAllSnippetsSeen();
    await showDialog<void>(
      context: context,
      builder: (_) => ListenableBuilder(
        listenable: vm,
        builder: (context, _) => ViewerSnippetHistoryDialog(
          snippets: vm.snippets,
          onOpenUrl: _openExternalUrl,
        ),
      ),
    );
  }

  Future<void> _openQuestionsDialog() async {
    final vm = widget.viewModel;
    await showDialog<void>(
      context: context,
      builder: (_) => ListenableBuilder(
        listenable: vm,
        builder: (context, _) => ViewerQuestionsDialog(viewModel: vm),
      ),
    );
  }

  Future<void> _toggleRaiseHand() async {
    final vm = widget.viewModel;
    if (vm.isMyHandRaised) {
      vm.lowerHand();
      return;
    }
    if (!vm.handsEnabled) return;
    if (vm.studentName.isNotEmpty) {
      vm.raiseHand();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 3),
            content: Text('Mão levantada como ${vm.studentName}.'),
            action: SnackBarAction(
              label: 'Alterar nome',
              onPressed: () {
                if (mounted) {
                  unawaited(
                    showViewerRaiseHandDialog(context: context, viewModel: vm),
                  );
                }
              },
            ),
          ),
        );
      return;
    }
    await showViewerRaiseHandDialog(context: context, viewModel: vm);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleFullscreenShortcut);
    widget.viewModel.removeListener(_syncScreenLock);
    _visibilitySubscription.cancel();
    _setScreenLockWanted(false);
    _releaseOrientation();
    _fullscreenSubscription?.cancel();
    _webkitSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.viewModel,
    builder: (context, _) {
      final vm = widget.viewModel;
      final snapshot = vm.snapshot;
      final displayed = vm.displayedSnapshot;
      final presenting =
          snapshot?.status == 'presenting' &&
          (snapshot!.isBlack ||
              snapshot.isWhiteboard ||
              snapshot.currentFrame != null);
      final ended = snapshot?.status == 'ended';
      final activeSnippet = presenting ? vm.activeSnippetNotification : null;
      final activeTimer = presenting ? vm.timer : null;
      final activePoll = presenting ? vm.poll : null;
      final activeProjectedQuestion = presenting && !snapshot.isBlack
          ? vm.projectedQuestion
          : null;

      return Scaffold(
        backgroundColor: presenting && snapshot.isBlack ? Colors.black : null,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final short = box.maxHeight < 480;
              final touchScreen = _touchScreen;
              final compactTouch =
                  touchScreen && box.biggest.shortestSide < 600;
              final sideControls =
                  presenting && (!touchScreen || box.maxWidth > box.maxHeight);
              final immersive = presenting && (_fullscreen || short);
              final gutter = sideControls && short
                  ? 0.0
                  : immersive
                  ? 8.0
                  : box.maxWidth < 600
                  ? 16.0
                  : 28.0;
              return Padding(
                padding: EdgeInsets.all(gutter),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!immersive && !short) ...[
                      Row(
                        children: [
                          Expanded(
                            child: presenting
                                ? Row(
                                    children: [
                                      const BrandSymbol(),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          snapshot.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: box.maxWidth < 600
                                                ? 19
                                                : 24,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  )
                                : const Brand(),
                          ),
                          if (presenting &&
                              (vm.handsEnabled || vm.isMyHandRaised)) ...[
                            const SizedBox(width: 8),
                            ViewerRaiseHandButton(
                              raised: vm.isMyHandRaised,
                              called: vm.isMyHandCalled,
                              queuePosition: vm.myHandQueuePosition,
                              compact: box.maxWidth < 600,
                              onPressed: _toggleRaiseHand,
                            ),
                          ],
                          if (presenting &&
                              (vm.questionsEnabled ||
                                  vm.questions.isNotEmpty)) ...[
                            const SizedBox(width: 8),
                            ViewerQuestionsButton(
                              pendingCount: vm.pendingQuestionCount,
                              compact: box.maxWidth < 600,
                              onPressed: _openQuestionsDialog,
                            ),
                          ],
                          if (presenting && vm.snippets.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            ViewerMuralButton(
                              unreadCount: vm.unreadSnippetCount,
                              onPressed: _openSnippetHistory,
                            ),
                          ],
                          if (vm.connected &&
                              (!presenting || snapshot.isBlack)) ...[
                            const SizedBox(width: 12),
                            StatusBadge(
                              ended
                                  ? 'Encerrada'
                                  : presenting
                                  ? 'Tela preta'
                                  : 'Conectado',
                              dark: true,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (!vm.connected)
                      ViewerConnectionNotice(
                        message: presenting
                            ? 'Reconectando… Último slide recebido.'
                            : snapshot == null
                            ? 'Conectando ao apresentador…'
                            : 'Reconectando ao apresentador…',
                        onRetry: vm.connect,
                      ),
                    Expanded(
                      child: presenting
                          ? Stack(
                              children: [
                                Positioned.fill(
                                  child: ViewerSlideArea(
                                    snapshot: displayed!,
                                    laser: vm.laser,
                                    annotations: vm.annotations,
                                    showLaser: vm.showLaser,
                                    onChooseSlide: vm.canNavigate
                                        ? _chooseSlide
                                        : null,
                                    onPrevious: vm.hasPrevious
                                        ? vm.previous
                                        : null,
                                    onNext: vm.hasNext ? vm.next : null,
                                    onFollowLive:
                                        vm.connected &&
                                            vm.isReading &&
                                            !displayed.isBlack
                                        ? vm.followLive
                                        : null,
                                    connected: vm.connected,
                                    presenterPosition:
                                        vm.connected &&
                                            !displayed.isBlack &&
                                            !displayed.isWhiteboard
                                        ? 'Professor no slide ${snapshot.slideIndex + 1}'
                                        : null,
                                    fullscreen: _fullscreen,
                                    sideControls: sideControls,
                                    showZoomMenu: !compactTouch,
                                    onFullscreen: _toggleFullscreen,
                                    isFavorite:
                                        !displayed.isWhiteboard &&
                                        !displayed.isBlack &&
                                        vm.isFavorite(displayed.slideIndex),
                                    onToggleFavorite:
                                        !displayed.isWhiteboard &&
                                            !displayed.isBlack
                                        ? () => vm.toggleFavorite(
                                            displayed.slideIndex,
                                          )
                                        : null,
                                    allowDownload: displayed.allowSlideDownload,
                                    onDownloadBytes:
                                        (bytes, slideNumber, isWhiteboard) =>
                                            vm.downloadPngBytes(
                                              bytes,
                                              slideNumber: slideNumber,
                                              isWhiteboard: isWhiteboard,
                                            ),
                                    noteText:
                                        displayed.isWhiteboard ||
                                            displayed.isBlack
                                        ? ''
                                        : vm.noteForSlide(displayed.slideIndex),
                                    hasNote:
                                        !displayed.isWhiteboard &&
                                        !displayed.isBlack &&
                                        vm.hasNote(displayed.slideIndex),
                                    hasAnyNotes: vm.hasAnyNotes,
                                    onNoteChanged:
                                        !displayed.isWhiteboard &&
                                            !displayed.isBlack
                                        ? (text) => vm.setNoteForSlide(
                                            displayed.slideIndex,
                                            text,
                                          )
                                        : null,
                                    onExportMarkdown: () =>
                                        vm.exportNotes(markdown: true),
                                    onExportText: () =>
                                        vm.exportNotes(markdown: false),
                                  ),
                                ),
                                if ((immersive || short) &&
                                    (vm.snippets.isNotEmpty ||
                                        vm.handsEnabled ||
                                        vm.isMyHandRaised ||
                                        vm.questionsEnabled ||
                                        vm.questions.isNotEmpty))
                                  Positioned(
                                    top: 10,
                                    left: 10,
                                    child: Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        if (vm.handsEnabled ||
                                            vm.isMyHandRaised)
                                          ViewerRaiseHandButton(
                                            raised: vm.isMyHandRaised,
                                            called: vm.isMyHandCalled,
                                            queuePosition:
                                                vm.myHandQueuePosition,
                                            compact: true,
                                            onPressed: _toggleRaiseHand,
                                          ),
                                        if (vm.questionsEnabled ||
                                            vm.questions.isNotEmpty)
                                          ViewerQuestionsButton(
                                            pendingCount:
                                                vm.pendingQuestionCount,
                                            compact: true,
                                            onPressed: _openQuestionsDialog,
                                          ),
                                        if (vm.snippets.isNotEmpty)
                                          ViewerMuralButton(
                                            unreadCount: vm.unreadSnippetCount,
                                            onPressed: _openSnippetHistory,
                                            compact: true,
                                          ),
                                      ],
                                    ),
                                  ),
                                if (vm.isMyHandCalled)
                                  Positioned(
                                    top: 10,
                                    left: 12,
                                    right: 12,
                                    child: Align(
                                      alignment: Alignment.topCenter,
                                      child: ViewerCalledHandBanner(
                                        onLowerHand: vm.lowerHand,
                                      ),
                                    ),
                                  ),
                                if (activeSnippet != null && !vm.isMyHandCalled)
                                  Positioned(
                                    top: 10,
                                    left: 12,
                                    right: 12,
                                    child: Align(
                                      alignment: Alignment.topCenter,
                                      child: ViewerSnippetToast(
                                        snippet: activeSnippet,
                                        onDismiss: vm.dismissSnippetNotification,
                                        onOpenUrl: _openExternalUrl,
                                      ),
                                    ),
                                  ),
                                if (activePoll != null)
                                  Positioned.fill(
                                    child: ViewerPollOverlay(
                                      poll: activePoll,
                                      votedOptionIndex: vm.votedOptionFor(
                                        activePoll.id,
                                      ),
                                      onVote: vm.votePoll,
                                    ),
                                  ),
                                if (activeProjectedQuestion != null)
                                  Positioned.fill(
                                    child: ViewerProjectedQuestionOverlay(
                                      question: activeProjectedQuestion,
                                      alignTop: activePoll != null,
                                    ),
                                  ),
                                if (activeTimer != null)
                                  Positioned.fill(
                                    child: ViewerTimerOverlay(
                                      timer: activeTimer,
                                      onFinished: playTimerFinishedChime,
                                    ),
                                  ),
                              ],
                            )
                          : ViewerMessage(
                              ended: ended,
                              connected: vm.connected || snapshot != null,
                              hasAnyNotes: vm.hasAnyNotes,
                              onExportMarkdown: () =>
                                  vm.exportNotes(markdown: true),
                              onExportText: () =>
                                  vm.exportNotes(markdown: false),
                            ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
    },
  );
}

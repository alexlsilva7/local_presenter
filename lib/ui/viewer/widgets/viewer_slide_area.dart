import 'dart:async';
import 'dart:ui' as ui show Image, ImageByteFormat, PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart'
    show
        PointerScrollEvent,
        PointerSignalEvent,
        kDoubleTapSlop,
        kDoubleTapTimeout;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';

import '../../../domain/entities/laser.dart';
import '../../../domain/entities/slide_annotation.dart';
import '../../../domain/entities/viewer_snapshot.dart';
import 'viewer_notes_panel.dart';
import 'viewer_slide.dart';
import '../../widgets/whiteboard.dart';
import 'viewer_slide_toolbar.dart';

class ViewerSlideArea extends StatefulWidget {
  const ViewerSlideArea({
    super.key,
    required this.snapshot,
    required this.laser,
    this.annotations,
    required this.fullscreen,
    this.sideControls = false,
    this.showZoomMenu = true,
    this.showLaser = true,
    this.onChooseSlide,
    this.onPrevious,
    this.onNext,
    this.onFollowLive,
    this.connected = true,
    this.presenterPosition,
    required this.onFullscreen,
    this.isFavorite = false,
    this.onToggleFavorite,
    this.allowDownload = false,
    this.onDownloadBytes,
    this.noteText = '',
    this.hasNote = false,
    this.hasAnyNotes = false,
    this.onNoteChanged,
    this.onExportMarkdown,
    this.onExportText,
  });

  final ViewerSnapshot snapshot;
  final ValueListenable<LaserMark?> laser;
  final ValueListenable<Map<String, List<SlideAnnotation>>>? annotations;
  final bool fullscreen, sideControls, showZoomMenu, connected;
  final VoidCallback onFullscreen;
  final bool showLaser;
  final VoidCallback? onChooseSlide, onPrevious, onNext, onFollowLive;
  final String? presenterPosition;
  final bool isFavorite, allowDownload, hasNote, hasAnyNotes;
  final VoidCallback? onToggleFavorite, onExportMarkdown, onExportText;
  final void Function(Uint8List bytes, int slideNumber, bool isWhiteboard)?
  onDownloadBytes;
  final String noteText;
  final ValueChanged<String>? onNoteChanged;

  @override
  State<ViewerSlideArea> createState() => _ViewerSlideAreaState();
}

class _ViewerSlideAreaState extends State<ViewerSlideArea> {
  static const _minZoom = 1.0;
  static const _maxZoom = 4.0;
  static const _doubleTapZoom = 2.0;
  static const _zoomStep = .25;
  static const _middle = Offset(.5, .5);

  double _zoom = _minZoom;
  Offset _center = _middle;
  ({double zoom, Offset anchor})? _gesture;
  final _touches = <int>{};
  ({int pointer, Offset start})? _swipe;
  Offset? _lastTapPosition;
  Timer? _doubleTapTimer;
  Timer? _zoomHintTimer;
  bool _showZoomHint = false;
  final _panFocus = FocusNode(debugLabel: 'Área do slide');
  final _captureKey = GlobalKey();
  bool _notesOpen = false;
  bool _downloading = false;

  void _clearPendingTap() {
    _doubleTapTimer?.cancel();
    _doubleTapTimer = null;
    _lastTapPosition = null;
  }

  @override
  void didUpdateWidget(ViewerSlideArea oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.snapshot;
    final current = widget.snapshot;
    if (previous.instance != current.instance ||
        previous.lesson != current.lesson ||
        previous.version != current.version ||
        previous.isWhiteboard != current.isWhiteboard ||
        previous.slideIndex != current.slideIndex) {
      _zoom = _minZoom;
      _center = _middle;
      _gesture = null;
      _zoomHintTimer?.cancel();
      _showZoomHint = false;
      _clearPendingTap();
    }
    if (current.isBlack || previous.position != current.position) {
      _swipe = null;
      _gesture = null;
      _clearPendingTap();
    }
  }

  @override
  void dispose() {
    _clearPendingTap();
    _zoomHintTimer?.cancel();
    _panFocus.dispose();
    super.dispose();
  }

  void _zoomTo(double next, Offset center) {
    final zoom = next.clamp(_minZoom, _maxZoom).toDouble();
    final nextCenter = zoom == _minZoom ? _middle : center;
    if (zoom == _zoom && nextCenter == _center) return;
    setState(() {
      _zoom = zoom;
      _center = nextCenter;
      if (!widget.showZoomMenu && zoom != _minZoom) {
        _showZoomHint = true;
      } else if (zoom == _minZoom) {
        _showZoomHint = false;
      }
    });
    _zoomHintTimer?.cancel();
    if (_showZoomHint) {
      _zoomHintTimer = Timer(const Duration(seconds: 4), () {
        if (mounted) setState(() => _showZoomHint = false);
      });
    }
  }

  KeyEventResult _handleSlideKey(
    KeyEvent event,
    _SlideGeometry geometry,
    Rect image,
  ) {
    final keyboard = HardwareKeyboard.instance;
    if ((event is! KeyDownEvent && event is! KeyRepeatEvent) ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final nextZoom = switch (event.logicalKey) {
      LogicalKeyboardKey.add ||
      LogicalKeyboardKey.equal ||
      LogicalKeyboardKey.numpadAdd => _zoom + _zoomStep,
      LogicalKeyboardKey.minus ||
      LogicalKeyboardKey.numpadSubtract => _zoom - _zoomStep,
      LogicalKeyboardKey.digit0 || LogicalKeyboardKey.numpad0 => _minZoom,
      _ => null,
    };
    if (nextZoom != null) {
      _zoomTo(nextZoom, _center);
      return KeyEventResult.handled;
    }
    // When not zoomed, use arrows / Page keys / Space to navigate slides.
    if (_zoom == _minZoom) {
      final nav = switch (event.logicalKey) {
        LogicalKeyboardKey.arrowLeft ||
        LogicalKeyboardKey.arrowUp ||
        LogicalKeyboardKey.pageUp => widget.onPrevious,
        LogicalKeyboardKey.arrowRight ||
        LogicalKeyboardKey.arrowDown ||
        LogicalKeyboardKey.pageDown ||
        LogicalKeyboardKey.space => widget.onNext,
        _ => null,
      };
      if (nav != null) {
        nav();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    final direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft => const Offset(-1, 0),
      LogicalKeyboardKey.arrowRight => const Offset(1, 0),
      LogicalKeyboardKey.arrowUp => const Offset(0, -1),
      LogicalKeyboardKey.arrowDown => const Offset(0, 1),
      _ => null,
    };
    if (direction == null) return KeyEventResult.ignored;
    final center = geometry.imagePoint(image, geometry.center + direction * 48);
    _zoomTo(_zoom, geometry.clampCenter(_zoom, center));
    return KeyEventResult.handled;
  }

  void _beginSwipe(PointerDownEvent event) {
    if (event.kind != ui.PointerDeviceKind.touch) return;
    _touches.add(event.pointer);
    if (_touches.length > 1) _clearPendingTap();
    _swipe =
        _touches.length == 1 &&
            _zoom == _minZoom &&
            !widget.snapshot.isBlack &&
            (widget.onPrevious != null || widget.onNext != null)
        ? (pointer: event.pointer, start: event.localPosition)
        : null;
  }

  void _finishSwipe(PointerUpEvent event) {
    _touches.remove(event.pointer);
    final swipe = _swipe;
    if (swipe == null || swipe.pointer != event.pointer) return;
    _swipe = null;
    if (_zoom != _minZoom || widget.snapshot.isBlack) return;
    final offset = event.localPosition - swipe.start;
    if (offset.dx.abs() < 48 || offset.dx.abs() < offset.dy.abs() * 1.4) return;
    _clearPendingTap();
    (offset.dx < 0 ? widget.onNext : widget.onPrevious)?.call();
  }

  void _cancelSwipe(PointerCancelEvent event) {
    _touches.remove(event.pointer);
    if (_swipe?.pointer == event.pointer) _swipe = null;
  }

  void _handleTapUp(Offset position, _SlideGeometry geometry, Rect image) {
    _panFocus.requestFocus();
    if (!image.contains(position)) {
      _clearPendingTap();
      return;
    }
    final edgeWidth = (image.width * .16).clamp(0.0, 80.0);
    final onLeftEdge =
        _zoom == _minZoom &&
        widget.onPrevious != null &&
        position.dx < image.left + edgeWidth;
    final onRightEdge =
        _zoom == _minZoom &&
        widget.onNext != null &&
        position.dx >= image.right - edgeWidth;
    if (onLeftEdge) {
      _clearPendingTap();
      widget.onPrevious!();
      return;
    }
    if (onRightEdge) {
      _clearPendingTap();
      widget.onNext!();
      return;
    }
    final lastTap = _lastTapPosition;
    if (lastTap != null && (position - lastTap).distance <= kDoubleTapSlop) {
      _clearPendingTap();
      if (_zoom > _minZoom) {
        _zoomTo(_minZoom, _middle);
      } else {
        final anchor = geometry.imagePoint(image, position);
        _zoomTo(_doubleTapZoom, geometry.clampCenter(_doubleTapZoom, anchor));
      }
      return;
    }
    _doubleTapTimer?.cancel();
    _lastTapPosition = position;
    _doubleTapTimer = Timer(kDoubleTapTimeout, () {
      _lastTapPosition = null;
      _doubleTapTimer = null;
    });
  }

  void _handlePointerSignal(
    PointerSignalEvent event,
    _SlideGeometry geometry,
    Rect image,
  ) {
    if (event is! PointerScrollEvent ||
        !HardwareKeyboard.instance.isControlPressed ||
        widget.snapshot.isBlack) {
      return;
    }
    final delta = event.scrollDelta.dy;
    if (delta == 0) return;
    final step = delta < 0 ? _zoomStep : -_zoomStep;
    final anchor = geometry.imagePoint(image, event.localPosition);
    _zoomTo(_zoom + step, geometry.clampCenter(_zoom + step, anchor));
  }

  Future<void> _downloadCurrentSlide() async {
    if (_downloading || widget.onDownloadBytes == null) return;
    final boundary =
        _captureKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) {
      _showDownloadMessage('Não foi possível capturar este slide agora.');
      return;
    }
    setState(() => _downloading = true);
    ui.Image? image;
    try {
      image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        _showDownloadMessage('Não foi possível gerar a imagem PNG.');
        return;
      }
      final bytes = byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );
      final snapshot = widget.snapshot;
      widget.onDownloadBytes?.call(
        bytes,
        snapshot.slideIndex + 1,
        snapshot.isWhiteboard,
      );
      _showDownloadMessage('Slide salvo como PNG.');
    } catch (_) {
      _showDownloadMessage('Não foi possível salvar o slide como PNG.');
    } finally {
      image?.dispose();
      if (mounted) {
        setState(() => _downloading = false);
      }
    }
  }

  void _showDownloadMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.snapshot;
    final zoomed = _zoom > _minZoom;
    final showZoomMenu = widget.showZoomMenu && !snapshot.isBlack;
    final page = snapshot.currentFrame;
    final canDownload =
        widget.allowDownload &&
        !snapshot.isBlack &&
        widget.onDownloadBytes != null;
    final canEditNotes = !snapshot.isBlack && widget.onNoteChanged != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Flex(
            direction: widget.sideControls ? Axis.horizontal : Axis.vertical,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    if (bounds.biggest.isEmpty) return const SizedBox.shrink();
                    final geometry = _SlideGeometry(
                      viewport: bounds.biggest,
                      slide: snapshot.isWhiteboard
                          ? whiteboardSize
                          : page == null
                          ? bounds.biggest
                          : Size(page.width.toDouble(), page.height.toDouble()),
                    );
                    final image = geometry.imageRect(
                      snapshot.isBlack ? _minZoom : _zoom,
                      _center,
                    );
                    final slide = Stack(
                      clipBehavior: Clip.hardEdge,
                      children: [
                        Positioned.fromRect(
                          rect: image,
                          child: ViewerSlideImage(
                            snapshot: snapshot,
                            laser: widget.laser,
                            annotations: widget.annotations,
                            showLaser: widget.showLaser,
                            captureKey: _captureKey,
                          ),
                        ),
                      ],
                    );
                    return Semantics(
                      label: 'Área do slide',
                      hint: zoomed
                          ? 'Use as setas para percorrer a imagem ampliada ou dê dois toques para restaurar o zoom.'
                          : widget.onPrevious != null || widget.onNext != null
                          ? 'Use as setas, Page Up/Down ou Espaço para navegar entre slides. Dê dois toques ou use mais e menos para zoom.'
                          : widget.showZoomMenu
                          ? 'Dê dois toques, use o menu Zoom do slide, a pinça ou as teclas mais e menos. Pressione zero para restaurar.'
                          : 'Dê dois toques, use a pinça ou as teclas mais e menos para ajustar o zoom. Pressione zero para restaurar.',
                      child: Focus(
                        canRequestFocus: !snapshot.isBlack,
                        focusNode: _panFocus,
                        onKeyEvent: (_, event) => snapshot.isBlack
                            ? KeyEventResult.ignored
                            : _handleSlideKey(event, geometry, image),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            MouseRegion(
                              cursor: zoomed && !snapshot.isBlack
                                  ? SystemMouseCursors.grab
                                  : MouseCursor.defer,
                              child: Listener(
                                onPointerDown: _beginSwipe,
                                onPointerUp: _finishSwipe,
                                onPointerCancel: _cancelSwipe,
                                onPointerSignal: snapshot.isBlack
                                    ? null
                                    : (event) => _handlePointerSignal(
                                        event,
                                        geometry,
                                        image,
                                      ),
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  excludeFromSemantics: true,
                                  onTapUp: snapshot.isBlack
                                      ? null
                                      : (details) => _handleTapUp(
                                          details.localPosition,
                                          geometry,
                                          image,
                                        ),
                                  onScaleStart: snapshot.isBlack
                                      ? null
                                      : (details) {
                                          _clearPendingTap();
                                          _gesture = (
                                            zoom: _zoom,
                                            anchor: geometry.imagePoint(
                                              image,
                                              details.localFocalPoint,
                                            ),
                                          );
                                        },
                                  onScaleUpdate: snapshot.isBlack
                                      ? null
                                      : (details) {
                                          final gesture = _gesture;
                                          if (gesture == null) return;
                                          final zoom =
                                              (gesture.zoom * details.scale)
                                                  .clamp(_minZoom, _maxZoom)
                                                  .toDouble();
                                          final center = geometry.centerFor(
                                            zoom,
                                            gesture.anchor,
                                            details.localFocalPoint,
                                          );
                                          _zoomTo(zoom, center);
                                        },
                                  onScaleEnd: snapshot.isBlack
                                      ? null
                                      : (_) => _gesture = null,
                                  child: slide,
                                ),
                              ),
                            ),
                            if (!widget.showZoomMenu &&
                                zoomed &&
                                _showZoomHint &&
                                !snapshot.isBlack)
                              Positioned(
                                top: 12,
                                right: 12,
                                child: Material(
                                  color: Theme.of(context).colorScheme.surface,
                                  borderRadius: BorderRadius.circular(24),
                                  elevation: 3,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(24),
                                    onTap: () => _zoomTo(_minZoom, _middle),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 12,
                                      ),
                                      child: Text(
                                        '${(_zoom * 100).round()}% · Ajustar',
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              ViewerSlideToolbar(
                whiteboard: snapshot.isWhiteboard && !snapshot.isBlack,
                whiteboardPage: snapshot.whiteboardPage,
                whiteboardPageCount: snapshot.whiteboardPageCount,
                positionLabel: snapshot.positionLabel,
                slideNumber: snapshot.slideIndex + 1,
                slideCount: snapshot.slides.length,
                step:
                    !snapshot.isWhiteboard &&
                        (snapshot.current?.stepCount ?? 1) > 1
                    ? 'Etapa ${snapshot.stepIndex}/${snapshot.current!.stepCount - 1}'
                    : null,
                fullscreen: widget.fullscreen,
                vertical: widget.sideControls,
                onFullscreen: widget.onFullscreen,
                onChooseSlide: widget.onChooseSlide,
                onPrevious: widget.onPrevious,
                onNext: widget.onNext,
                onFollowLive: widget.onFollowLive,
                onZoomIn: showZoomMenu && _zoom < _maxZoom
                    ? () => _zoomTo(_zoom + _zoomStep, _center)
                    : null,
                onZoomOut: showZoomMenu && zoomed
                    ? () => _zoomTo(_zoom - _zoomStep, _center)
                    : null,
                onZoomReset: showZoomMenu && zoomed
                    ? () => _zoomTo(_minZoom, _middle)
                    : null,
                connected: widget.connected,
                presenterPosition: widget.presenterPosition,
                isFavorite: widget.isFavorite,
                onToggleFavorite: snapshot.isBlack
                    ? null
                    : widget.onToggleFavorite,
                notesOpen: _notesOpen && canEditNotes,
                hasNote: widget.hasNote,
                onToggleNotes: canEditNotes
                    ? () => setState(() => _notesOpen = !_notesOpen)
                    : null,
                onDownloadSlide: canDownload ? _downloadCurrentSlide : null,
              ),
            ],
          ),
        ),
        if (_notesOpen && canEditNotes)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: SingleChildScrollView(
                primary: false,
                child: ViewerNotesPanel(
                  slideNumber: snapshot.slideIndex + 1,
                  slideTitle: snapshot.current?.title ?? '',
                  note: widget.noteText,
                  hasAnyNotes: widget.hasAnyNotes,
                  onChanged: widget.onNoteChanged!,
                  onExportMarkdown: widget.onExportMarkdown ?? () {},
                  onExportText: widget.onExportText ?? () {},
                  onClose: () => setState(() => _notesOpen = false),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SlideGeometry {
  _SlideGeometry({required this.viewport, required Size slide})
    : fitted = applyBoxFit(BoxFit.contain, slide, viewport).destination;

  final Size viewport, fitted;
  Offset get center => viewport.center(Offset.zero);

  double _limit(double position, double scaled, double visible) {
    if (scaled <= visible) return .5;
    final half = visible / (2 * scaled);
    return position.clamp(half, 1 - half).toDouble();
  }

  Offset clampCenter(double zoom, Offset point) => Offset(
    _limit(point.dx, fitted.width * zoom, viewport.width),
    _limit(point.dy, fitted.height * zoom, viewport.height),
  );

  Rect imageRect(double zoom, Offset point) {
    final size = fitted * zoom;
    final focus = clampCenter(zoom, point);
    return Rect.fromLTWH(
      center.dx - size.width * focus.dx,
      center.dy - size.height * focus.dy,
      size.width,
      size.height,
    );
  }

  Offset imagePoint(Rect image, Offset location) => Offset(
    (location.dx - image.left) / image.width,
    (location.dy - image.top) / image.height,
  );

  Offset centerFor(double zoom, Offset anchor, Offset location) {
    final displacement = center - location;
    return clampCenter(
      zoom,
      anchor +
          Offset(
            displacement.dx / (fitted.width * zoom),
            displacement.dy / (fitted.height * zoom),
          ),
    );
  }
}

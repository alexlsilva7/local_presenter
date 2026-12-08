import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../domain/entities/laser.dart' show LaserPoint;
import '../../../domain/entities/slide_annotation.dart';
import '../../widgets/laser_overlay.dart' show slideImageRect;
import '../../widgets/slide_annotation_overlay.dart';
import '../../widgets/whiteboard.dart' show whiteboardImageRect;
import '../presenter_view_model.dart';

typedef _TextEdit = ({
  LaserPoint point,
  AnnotationColor color,
  AnnotationStrokeWidth strokeWidth,
  AnnotationTextSize? textSize,
  SlideAnnotation? original,
});

class PresenterAnnotationSurface extends StatefulWidget {
  const PresenterAnnotationSurface({
    super.key,
    required this.viewModel,
    required this.slideSize,
    required this.revision,
    required this.tool,
    required this.child,
  });

  final PresenterViewModel viewModel;
  final Size slideSize;
  final int revision;
  final AnnotationTool tool;
  final Widget child;

  @override
  State<PresenterAnnotationSurface> createState() =>
      _PresenterAnnotationSurfaceState();
}

class _PresenterAnnotationSurfaceState
    extends State<PresenterAnnotationSurface> {
  PresenterViewModel get _vm => widget.viewModel;
  final _points = <LaserPoint>[];
  final _erased = <SlideAnnotation>{};
  int? _pointer;
  Offset? _lastErase;
  late AnnotationColor _strokeColor;
  late AnnotationStrokeWidth _strokeWidth;

  SlideAnnotation? _dragged;
  Offset? _dragStart;
  Rect? _dragBounds;
  Offset _delta = Offset.zero;
  bool _draggingWhiteboardImage = false;
  bool _resizingWhiteboardImage = false;
  int? _draggedWhiteboardPage;
  String? _draggedWhiteboardImagePath;
  WhiteboardImagePlacement? _dragStartPlacement;
  bool _hoveringWhiteboardImage = false;
  int? _hoveringCornerIndex;
  Offset? _doubleTapPosition;
  final _textController = TextEditingController();
  final _textFocus = FocusNode(debugLabel: 'Texto da anotação');
  final _textShortcuts = ShortcutManager(modal: true);
  _TextEdit? _textEdit;

  SlideAnnotation? _hit(Offset position, Rect image) {
    if (_vm.laserEnabled || _vm.spotlightEnabled) return null;
    if (image.contains(position)) {
      for (final mark in _vm.committedAnnotations.reversed) {
        final geometry = AnnotationGeometry(mark, image.size);
        final hit = geometry.hits(position - image.topLeft);
        geometry.text?.dispose();
        if (hit) {
          return mark;
        }
      }
    }
    return null;
  }

  Rect? _whiteboardImageLocalRect(Size boardSize) {
    final wbImg = _vm.snapshot.whiteboardImage;
    if (!_vm.snapshot.isWhiteboard || wbImg == null) return null;
    final imgSize = wbImg.width > 0 && wbImg.height > 0
        ? Size(wbImg.width.toDouble(), wbImg.height.toDouble())
        : null;
    return whiteboardImageRect(
      boardSize,
      _vm.whiteboardImagePlacement,
      imageSize: imgSize,
    );
  }

  List<Offset> _cornersOf(Rect rect) => [
    rect.topLeft,
    rect.topRight,
    rect.bottomRight,
    rect.bottomLeft,
  ];

  int? _hitCornerIndex(Offset localPoint, Rect rect) {
    const hitRadius = 15.0;
    final corners = _cornersOf(rect);
    for (var i = 0; i < corners.length; i++) {
      if ((localPoint - corners[i]).distance <= hitRadius) return i;
    }
    return null;
  }

  void _startMove(Offset position, Rect image) {
    final mark = _hit(position, image);
    _vm.selectAnnotation(mark);
    if (mark != null) {
      final geometry = AnnotationGeometry(mark, image.size);
      _dragBounds = geometry.bounds;
      geometry.text?.dispose();
      _dragged = mark;
      _dragStart = position;
      _delta = Offset.zero;
      return;
    }
    final wbRect = _whiteboardImageLocalRect(image.size);
    if (wbRect == null) return;
    final local = position - image.topLeft;
    final corner = _hitCornerIndex(local, wbRect);
    if (corner != null) {
      _resizingWhiteboardImage = true;
      _hoveringCornerIndex = corner;
      _draggedWhiteboardPage = _vm.snapshot.whiteboardPage;
      _draggedWhiteboardImagePath = _vm.snapshot.whiteboardImage?.path;
      _dragStart = position;
      _dragStartPlacement = _vm.whiteboardImagePlacement;
      setState(() {});
      return;
    }
    if (wbRect.contains(local)) {
      _draggingWhiteboardImage = true;
      _draggedWhiteboardPage = _vm.snapshot.whiteboardPage;
      _draggedWhiteboardImagePath = _vm.snapshot.whiteboardImage?.path;
      _dragStart = position;
      _dragStartPlacement = _vm.whiteboardImagePlacement;
      setState(() {});
    }
  }

  void _move(Offset position, Rect image) {
    if (_resizingWhiteboardImage) {
      final start = _dragStart;
      final initial = _dragStartPlacement;
      if (start == null || initial == null || image.isEmpty) return;
      final center = Offset(
        image.left + image.width * initial.x,
        image.top + image.height * initial.y,
      );
      final startDist = (start - center).distance;
      if (startDist < 8) return;
      final currentDist = (position - center).distance;
      final nextScale = (initial.scale * (currentDist / startDist)).clamp(
        0.15,
        1.0,
      );
      _vm.setWhiteboardImagePlacement(initial.copyWith(scale: nextScale));
      return;
    }
    if (_draggingWhiteboardImage) {
      final start = _dragStart;
      final initial = _dragStartPlacement;
      if (start == null || initial == null || image.isEmpty) return;
      final dx = (position.dx - start.dx) / image.width;
      final dy = (position.dy - start.dy) / image.height;
      _vm.setWhiteboardImagePlacement(
        initial.copyWith(
          x: (initial.x + dx).clamp(0.05, 0.95),
          y: (initial.y + dy).clamp(0.05, 0.95),
        ),
      );
      return;
    }
    final mark = _dragged;
    if (mark == null || image.isEmpty) return;
    final bounds = _dragBounds!;
    final offset = position - _dragStart!;
    final dx = offset.dx.clamp(
      math.min(0.0, -bounds.left),
      math.max(0.0, image.width - bounds.right),
    );
    final dy = offset.dy.clamp(
      math.min(0.0, -bounds.top),
      math.max(0.0, image.height - bounds.bottom),
    );
    final delta = Offset(dx / image.width, dy / image.height);
    if (delta == _delta) return;
    _delta = delta;
    _vm.editAnnotation(
      mark,
      mark.translated(delta.dx, delta.dy),
      widget.revision,
      preview: true,
    );
  }

  void _finishMove({bool cancel = false}) {
    if (_draggingWhiteboardImage || _resizingWhiteboardImage) {
      if (cancel && _dragStartPlacement != null) {
        _vm.setWhiteboardImagePlacement(_dragStartPlacement!);
      }
      _draggingWhiteboardImage = false;
      _resizingWhiteboardImage = false;
      _draggedWhiteboardPage = null;
      _draggedWhiteboardImagePath = null;
      _dragStartPlacement = null;
      _dragStart = null;
      if (mounted) setState(() {});
      return;
    }
    final mark = _dragged;
    if (mark == null) return;
    if (cancel || _delta == Offset.zero) {
      _vm.cancelAnnotation(widget.revision);
    } else {
      _vm.editAnnotation(
        mark,
        mark.translated(_delta.dx, _delta.dy),
        widget.revision,
      );
    }
    _dragged = null;
  }

  LaserPoint _project(Offset point, Rect image) => (
    x: ((point.dx - image.left) / image.width).clamp(0.0, 1.0),
    y: ((point.dy - image.top) / image.height).clamp(0.0, 1.0),
  );

  void _erase(Offset position, Rect image) {
    final end = position - image.topLeft;
    final start = _lastErase ?? end;
    final samples = math.max(1, ((end - start).distance / 5).ceil());
    for (final mark in _vm.committedAnnotations) {
      if (_erased.contains(mark)) continue;
      final geometry = AnnotationGeometry(mark, image.size);
      for (var i = 0; i <= samples; i++) {
        if (geometry.hits(Offset.lerp(start, end, i / samples)!)) {
          _erased.add(mark);
          break;
        }
      }
      geometry.text?.dispose();
    }
    _lastErase = end;
  }

  void _placeText(LaserPoint point, Size size, {SlideAnnotation? original}) {
    if (_textEdit != null || !_vm.canAnnotate) return;
    final text = original?.text ?? '';
    final textSize = original == null
        ? _vm.annotationTextSize
        : original.textSize;
    final strokeWidth = original?.strokeWidth ?? _strokeWidth;
    final fontSize = annotationTextSize(size, strokeWidth, textSize);
    _textController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(() {
      _textEdit = (
        point: original != null
            ? point
            : (
                x: math.min(point.x, 1 - math.min(96 / size.width, .5)),
                y: math.min(point.y, 1 - fontSize * 1.4 / size.height),
              ),
        color: original?.color ?? _strokeColor,
        strokeWidth: strokeWidth,
        textSize: textSize,
        original: original,
      );
    });
    _textFocus.requestFocus();
  }

  void _finishText(_TextEdit edit, int revision, {bool cancel = false}) {
    if (!mounted || _textEdit != edit) return;
    final text = _textController.text.trim();
    setState(() => _textEdit = null);
    _textFocus.unfocus(disposition: UnfocusDisposition.previouslyFocusedChild);
    if (cancel || text.isEmpty) return;
    final original = edit.original;
    if (original == null) {
      _vm.commitAnnotation(
        SlideAnnotation(
          AnnotationTool.text,
          [edit.point],
          text: text,
          color: edit.color,
          strokeWidth: edit.strokeWidth,
          textSize: edit.textSize,
        ),
        revision,
      );
    } else if (text != original.text) {
      _vm.editAnnotation(original, original.withText(text), revision);
    }
  }

  SlideAnnotation _mark(AnnotationTool tool, LaserPoint point) =>
      SlideAnnotation(
        tool,
        tool == AnnotationTool.pen || tool == AnnotationTool.highlighter
            ? List.unmodifiable([..._points, point])
            : [_points.first, point],
        color: _strokeColor,
        strokeWidth: _strokeWidth,
      );

  void _reset() {
    _dragged = null;
    _draggingWhiteboardImage = false;
    _resizingWhiteboardImage = false;
    _draggedWhiteboardPage = null;
    _draggedWhiteboardImagePath = null;
    _dragStartPlacement = null;
    _hoveringWhiteboardImage = false;
    _hoveringCornerIndex = null;
    _doubleTapPosition = null;
    _pointer = null;
    _points.clear();
    _erased.clear();
    _lastErase = null;
  }

  @override
  void didUpdateWidget(PresenterAnnotationSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Moving or resizing a pasted whiteboard image emits a new snapshot revision
    // on every frame; preserve the active gesture while staying on the same image.
    final sameWhiteboardGesture =
        (_draggingWhiteboardImage || _resizingWhiteboardImage) &&
        oldWidget.tool == widget.tool &&
        _vm.canAnnotate &&
        !_vm.laserEnabled &&
        !_vm.spotlightEnabled &&
        _vm.snapshot.isWhiteboard &&
        _vm.snapshot.whiteboardPage == _draggedWhiteboardPage &&
        _vm.snapshot.whiteboardImage?.path == _draggedWhiteboardImagePath;
    if (!sameWhiteboardGesture &&
        (oldWidget.revision != widget.revision ||
            oldWidget.tool != widget.tool ||
            !_vm.canAnnotate ||
            _vm.laserEnabled ||
            _vm.spotlightEnabled)) {
      _reset();
      _textEdit = null;
    }
  }

  @override
  void dispose() {
    _textFocus.dispose();
    _textController.dispose();
    _textShortcuts.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tool = widget.tool;
    final revision = widget.revision;
    return LayoutBuilder(
      builder: (context, bounds) {
        final image = slideImageRect(widget.slideSize, bounds.biggest);
        final cursor =
            tool == AnnotationTool.cursor &&
            !_vm.laserEnabled &&
            !_vm.spotlightEnabled;
        final edit = _textEdit;
        final wbRect = cursor ? _whiteboardImageLocalRect(image.size) : null;
        final activeWbInteraction =
            _hoveringWhiteboardImage ||
            _draggingWhiteboardImage ||
            _resizingWhiteboardImage ||
            _hoveringCornerIndex != null;
        final activeCorner = _hoveringCornerIndex;
        final mouseCursor = _resizingWhiteboardImage || activeCorner != null
            ? ((activeCorner == 0 || activeCorner == 2)
                  ? SystemMouseCursors.resizeUpLeftDownRight
                  : SystemMouseCursors.resizeUpRightDownLeft)
            : _draggingWhiteboardImage
            ? SystemMouseCursors.grabbing
            : (wbRect != null && _hoveringWhiteboardImage
                  ? SystemMouseCursors.grab
                  : MouseCursor.defer);
        return Stack(
          fit: StackFit.expand,
          children: [
            MouseRegion(
              cursor: mouseCursor,
              onHover: wbRect != null
                  ? (event) {
                      final local = event.localPosition - image.topLeft;
                      final corner = _hitCornerIndex(local, wbRect);
                      final over =
                          corner != null ||
                          (wbRect.contains(local) &&
                              _hit(event.localPosition, image) == null);
                      if (over != _hoveringWhiteboardImage ||
                          corner != _hoveringCornerIndex) {
                        setState(() {
                          _hoveringWhiteboardImage = over;
                          _hoveringCornerIndex = corner;
                        });
                      }
                    }
                  : null,
              onExit: (_hoveringWhiteboardImage || _hoveringCornerIndex != null)
                  ? (_) => setState(() {
                      _hoveringWhiteboardImage = false;
                      _hoveringCornerIndex = null;
                    })
                  : null,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                dragStartBehavior: DragStartBehavior.down,
                onDoubleTapDown: cursor
                    ? (event) => _doubleTapPosition = event.localPosition
                    : null,
                onDoubleTap: cursor
                    ? () {
                        final point = _doubleTapPosition;
                        if (point == null) return;
                        final mark = _hit(point, image);
                        _vm.selectAnnotation(mark);
                        if (mark?.tool == AnnotationTool.text) {
                          _placeText(
                            mark!.points.first,
                            image.size,
                            original: mark,
                          );
                        }
                      }
                    : null,
                onPanStart: cursor
                    ? (event) => _startMove(event.localPosition, image)
                    : null,
                onPanUpdate: cursor
                    ? (event) => _move(event.localPosition, image)
                    : null,
                onPanEnd: cursor ? (_) => _finishMove() : null,
                onPanCancel: cursor ? () => _finishMove(cancel: true) : null,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Listener(
                      onPointerDown: cursor
                          ? (event) {
                              if (event.buttons == kPrimaryButton) {
                                if (edit != null) _finishText(edit, revision);
                                _vm.selectAnnotation(
                                  _hit(event.localPosition, image),
                                );
                              }
                            }
                          : null,
                      child: widget.child,
                    ),
                    ListenableBuilder(
                      listenable: _vm.annotationChanges,
                      builder: (context, _) => SlideAnnotationOverlay(
                        slideSize: widget.slideSize,
                        marks: edit?.original == null
                            ? _vm.visibleAnnotations
                            : [
                                for (final mark in _vm.visibleAnnotations)
                                  if (!identical(mark, edit!.original)) mark,
                              ],
                        selected: _vm.visibleSelection,
                      ),
                    ),
                    if (wbRect != null) ...[
                      Positioned.fromRect(
                        rect: wbRect.shift(image.topLeft),
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: Theme.of(context).colorScheme.primary
                                    .withValues(
                                      alpha: activeWbInteraction ? 0.92 : 0.48,
                                    ),
                                width: activeWbInteraction ? 2 : 1.4,
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ),
                      for (final corner in _cornersOf(
                        wbRect.shift(image.topLeft),
                      ))
                        Positioned(
                          left: corner.dx - 6,
                          top: corner.dy - 6,
                          width: 12,
                          height: 12,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Theme.of(context).colorScheme.primary,
                                  width: 2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.28),
                                    blurRadius: 3,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                    if (tool != AnnotationTool.cursor)
                      MouseRegion(
                        cursor: tool == AnnotationTool.text
                            ? SystemMouseCursors.text
                            : SystemMouseCursors.precise,
                        child: Listener(
                          behavior: HitTestBehavior.opaque,
                          onPointerDown: (event) {
                            if (_pointer != null ||
                                event.buttons & kPrimaryButton == 0 ||
                                !image.contains(event.localPosition)) {
                              return;
                            }
                            if (edit != null) _finishText(edit, revision);
                            _pointer = event.pointer;
                            _strokeColor = _vm.annotationColor;
                            _strokeWidth = _vm.annotationStrokeWidth;
                            _points.add(_project(event.localPosition, image));
                            if (tool == AnnotationTool.eraser) {
                              _erase(event.localPosition, image);
                            }
                          },
                          onPointerMove: (event) {
                            if (event.pointer != _pointer || image.isEmpty) {
                              return;
                            }
                            if (tool == AnnotationTool.text) return;
                            if (tool == AnnotationTool.eraser) {
                              _erase(event.localPosition, image);
                              return;
                            }
                            final point = _project(event.localPosition, image);
                            final mark = _mark(tool, point);
                            if ((tool == AnnotationTool.pen ||
                                    tool == AnnotationTool.highlighter) &&
                                _points.last != point) {
                              _points.add(point);
                              if (_points.length > 1024) {
                                for (
                                  var i = _points.length - 2;
                                  i > 0;
                                  i -= 2
                                ) {
                                  _points.removeAt(i);
                                }
                              }
                            }
                            _vm.previewAnnotation(mark, revision);
                          },
                          onPointerCancel: (event) {
                            if (event.pointer != _pointer) return;
                            _reset();
                            _vm.cancelAnnotation(revision);
                          },
                          onPointerUp: (event) {
                            if (event.pointer != _pointer || image.isEmpty) {
                              return;
                            }
                            final point = _project(event.localPosition, image);
                            if (tool == AnnotationTool.text) {
                              _placeText(_points.first, image.size);
                            } else if (tool == AnnotationTool.eraser) {
                              _erase(event.localPosition, image);
                              _vm.eraseAnnotations(_erased, revision);
                            } else if (tool == AnnotationTool.pen ||
                                tool == AnnotationTool.highlighter ||
                                _points.first != point) {
                              _vm.commitAnnotation(
                                _mark(tool, point),
                                revision,
                              );
                            } else {
                              _vm.cancelAnnotation(revision);
                            }
                            _reset();
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (edit != null && !image.isEmpty)
              _InlineAnnotationEditor(
                image: image,
                point: edit.point,
                fontSize: annotationTextSize(
                  image.size,
                  edit.strokeWidth,
                  edit.textSize,
                ),
                controller: _textController,
                focusNode: _textFocus,
                shortcuts: _textShortcuts,
                onConfirm: () => _finishText(edit, revision),
                onCancel: () => _finishText(edit, revision, cancel: true),
              ),
          ],
        );
      },
    );
  }
}

class _InlineAnnotationEditor extends StatelessWidget {
  const _InlineAnnotationEditor({
    required this.image,
    required this.point,
    required this.fontSize,
    required this.controller,
    required this.focusNode,
    required this.shortcuts,
    required this.onConfirm,
    required this.onCancel,
  });

  final Rect image;
  final LaserPoint point;
  final double fontSize;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ShortcutManager shortcuts;
  final VoidCallback onConfirm, onCancel;

  @override
  Widget build(BuildContext context) {
    final anchorX = image.left + point.x * image.width;
    final width = math.min(
      image.width,
      (image.right - anchorX + 8).clamp(96.0, 320.0),
    );
    final height = math.min(image.height, math.max(42.0, fontSize * 1.4 + 12));
    final colors = Theme.of(context).colorScheme;
    return Positioned(
      left: (anchorX - 8).clamp(image.left, image.right - width),
      top: (image.top + point.y * image.height - 6).clamp(
        image.top,
        image.bottom - height,
      ),
      width: width,
      height: height,
      child: Shortcuts.manager(
        manager: shortcuts,
        child: DefaultTextEditingShortcuts(
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): onCancel,
            },
            child: Semantics(
              label: 'Texto da anotação',
              hint: 'Enter para confirmar. Esc para cancelar.',
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                maxLength: 160,
                textInputAction: TextInputAction.done,
                onEditingComplete: onConfirm,
                onTapOutside: (_) => onConfirm(),
                textAlignVertical: TextAlignVertical.center,
                style: TextStyle(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w700,
                ),
                decoration: InputDecoration(
                  counterText: '',
                  isDense: true,
                  hintText: 'Digite aqui',
                  filled: true,
                  fillColor: colors.surface,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

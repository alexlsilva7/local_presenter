import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../domain/entities/slide_annotation.dart';

class PresentationAnnotations extends ChangeNotifier {
  final _frames = <String, _AnnotationHistory>{};
  String? _previewFrame;
  SlideAnnotation? _preview;
  int? _replacementIndex;
  int? get replacementIndex => _replacementIndex;
  Timer? _previewInterval;
  String? changedFrame;
  bool changedPreview = false;

  Iterable<String> get annotatedFrames => {..._frames.keys, ?_previewFrame};

  List<SlideAnnotation> marks(String? frame) =>
      _frames[frame]?.marks ?? const [];

  SlideAnnotation? previewFor(String? frame) =>
      frame != null && frame == _previewFrame ? _preview : null;

  List<SlideAnnotation> visibleMarks(String? frame) => [
    for (final (index, mark) in marks(frame).indexed)
      if (_previewFrame == frame && index == _replacementIndex)
        _preview!
      else
        mark,
    if (_replacementIndex == null) ?previewFor(frame),
  ];

  bool canUndo(String? frame) => _frames[frame]?.undo.isNotEmpty ?? false;
  bool canRedo(String? frame) => _frames[frame]?.redo.isNotEmpty ?? false;

  void preview(
    String frame,
    SlideAnnotation mark, {
    SlideAnnotation? replacing,
  }) {
    final index = replacing == null ? null : marks(frame).indexOf(replacing);
    if (index == -1) return;
    _replacementIndex = index;
    _previewFrame = frame;
    _preview = mark;
    _previewInterval ??= Timer(const Duration(milliseconds: 32), () {
      _previewInterval = null;
      _changed(frame, preview: true);
    });
  }

  void cancelPreview({bool publish = true}) {
    final frame = _previewFrame;
    _previewInterval?.cancel();
    _previewInterval = null;
    _previewFrame = null;
    _preview = null;
    _replacementIndex = null;
    if (publish && frame != null) _changed(frame);
  }

  void add(String frame, SlideAnnotation mark) =>
      _replace(frame, [...marks(frame), mark]);

  void replaceMark(
    String frame,
    SlideAnnotation before,
    SlideAnnotation after,
  ) {
    if (!marks(frame).contains(before)) return;
    _replace(frame, [
      for (final mark in marks(frame)) identical(mark, before) ? after : mark,
    ]);
  }

  void erase(String frame, Set<SlideAnnotation> erased) {
    if (erased.isEmpty) return;
    _replace(
      frame,
      marks(frame).where((mark) => !erased.contains(mark)).toList(),
    );
  }

  void clear(String frame) {
    if (marks(frame).isNotEmpty) _replace(frame, const []);
  }

  void _replace(String frame, List<SlideAnnotation> marks) {
    cancelPreview(publish: false);
    final history = _frames.putIfAbsent(frame, _AnnotationHistory.new);
    history.undo.add(history.marks);
    if (history.undo.length > 50) history.undo.removeAt(0);
    history.redo.clear();
    history.marks = List.unmodifiable(marks);
    _changed(frame);
  }

  void undo(String frame) {
    if (!canUndo(frame)) return;
    cancelPreview(publish: false);
    final history = _frames[frame]!;
    history.redo.add(history.marks);
    history.marks = history.undo.removeLast();
    _changed(frame);
  }

  void redo(String frame) {
    if (!canRedo(frame)) return;
    cancelPreview(publish: false);
    final history = _frames[frame]!;
    history.undo.add(history.marks);
    history.marks = history.redo.removeLast();
    _changed(frame);
  }

  void reset() {
    cancelPreview(publish: false);
    _frames.clear();
    changedFrame = null;
    changedPreview = false;
  }

  void _changed(String frame, {bool preview = false}) {
    changedFrame = frame;
    changedPreview = preview;
    notifyListeners();
  }

  @override
  void dispose() {
    reset();
    super.dispose();
  }
}

class _AnnotationHistory {
  List<SlideAnnotation> marks = const [];
  final undo = <List<SlideAnnotation>>[];
  final redo = <List<SlideAnnotation>>[];
}

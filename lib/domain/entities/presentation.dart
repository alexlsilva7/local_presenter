import 'dart:async';

import 'package:flutter/foundation.dart' show ChangeNotifier;

import 'audience_navigation.dart';
import 'slide_annotation.dart';

/// Readiness of a local PDF page. Only finished files are read by consumers.
class PagePreparation extends ChangeNotifier {
  PagePreparation(
    this._onPriority, {
    Future<bool> Function()? onRetry,
    // Keep the public onRetry argument while storing it in the private field.
    // ignore: prefer_initializing_formals
  }) : _onRetry = onRetry;
  void Function()? _onPriority;
  Future<bool> Function()? _onRetry;
  Completer<bool> _completion = Completer<bool>();
  bool? _result;
  bool _retrying = false;
  bool? get result => _result;
  bool get isRetrying => _retrying;
  bool get canRetry => _onRetry != null && _result == false && !_retrying;
  Future<bool> get ready => _completion.future;

  void prioritize() => _onPriority?.call();

  void clearPriority() => _onPriority = null;

  void setRetryHandler(Future<bool> Function()? handler) {
    _onRetry = handler;
    notifyListeners();
  }

  void finish(bool success) {
    _result = success;
    _retrying = false;
    if (!_completion.isCompleted) _completion.complete(success);
    notifyListeners();
  }

  Future<bool> retry() async {
    if (!canRetry) return _result == true;
    _retrying = true;
    _result = null;
    _completion = Completer<bool>();
    notifyListeners();
    bool ok;
    try {
      ok = await _onRetry!();
    } catch (_) {
      ok = false;
    }
    finish(ok);
    return ok;
  }
}

enum PresentationStatus {
  waiting,
  local,
  presenting,
  ended;

  bool get isActive => this == local || this == presenting;
}

class SlideFrame {
  const SlideFrame({
    required this.fileName,
    required this.path,
    required this.width,
    required this.height,
    this.preparation,
  });
  final String fileName, path;
  final int width, height;
  final PagePreparation? preparation;
}

class Slide extends SlideFrame {
  // Keep the existing named constructor usable for single-frame imports.
  const Slide({
    required super.fileName,
    required super.path,
    required super.width,
    required super.height,
    super.preparation,
    required this.title,
    this.notes = '',
    this.hidden = false,
    this.removable = false,
    List<SlideFrame> frames = const [],
    // Keep the public frames argument while storing the optional sequence.
    // ignore: prefer_initializing_formals
  }) : _frames = frames;
  factory Slide.withFrames({
    required String title,
    required List<SlideFrame> frames,
    String notes = '',
    bool hidden = false,
    bool removable = false,
  }) => Slide(
    notes: notes,
    hidden: hidden,
    removable: removable,
    fileName: frames.first.fileName,
    path: frames.first.path,
    width: frames.first.width,
    height: frames.first.height,
    preparation: frames.first.preparation,
    title: title,
    frames: List.unmodifiable(frames),
  );
  final String title;
  final String notes;
  final bool hidden;
  final bool removable;
  final List<SlideFrame> _frames;
  Slide copyWith({bool? hidden, String? title, bool? removable}) => Slide(
    fileName: fileName,
    path: path,
    width: width,
    height: height,
    preparation: preparation,
    title: title ?? this.title,
    notes: notes,
    hidden: hidden ?? this.hidden,
    removable: removable ?? this.removable,
    frames: _frames,
  );
  List<SlideFrame> get frames => _frames.isEmpty
      ? [
          SlideFrame(
            fileName: fileName,
            path: path,
            width: width,
            height: height,
            preparation: preparation,
          ),
        ]
      : _frames;
}

class Presentation {
  const Presentation({
    required this.version,
    required this.title,
    required this.directory,
    required this.slides,
    this.isStaticPptx = false,
  });
  final String version;
  final String title;
  final String directory;
  final List<Slide> slides;
  final bool isStaticPptx;
}

class PresentationSnapshot {
  const PresentationSnapshot({
    required this.instance,
    required this.revision,
    required this.status,
    required this.slideIndex,
    required this.isBlack,
    this.isWhiteboard = false,
    this.whiteboardPage = 0,
    this.whiteboardPageCount = 1,
    this.whiteboardBackground = WhiteboardBackground.plain,
    this.whiteboardImage,
    this.whiteboardImagePlacement = const WhiteboardImagePlacement(),
    this.keepAnnotationsAcrossSteps = true,
    this.allowSlideDownload = true,
    this.stepIndex = 0,
    this.presentation,
    this.navigation = AudienceNavigation.live,
    this.furthest = (slideIndex: 0, stepIndex: 0),
    this.lesson = 0,
  });
  final String instance;
  final int revision;
  final PresentationStatus status;
  final int slideIndex;
  final int stepIndex;
  final bool isBlack;
  final bool isWhiteboard;
  final int whiteboardPage;
  final int whiteboardPageCount;
  final WhiteboardBackground whiteboardBackground;
  final SlideFrame? whiteboardImage;
  final WhiteboardImagePlacement whiteboardImagePlacement;
  final bool keepAnnotationsAcrossSteps;
  final bool allowSlideDownload;

  String? annotationFrameFor(int slideIndex, int stepIndex) {
    final deck = presentation;
    if (deck == null || slideIndex < 0 || slideIndex >= deck.slides.length) {
      return null;
    }
    final slide = deck.slides[slideIndex];
    if (keepAnnotationsAcrossSteps) return slide.fileName;
    if (stepIndex < 0 || stepIndex >= slide.frames.length) return null;
    return slide.frames[stepIndex].fileName;
  }

  String? get annotationFrame => isWhiteboard
      ? whiteboardFrameFor(whiteboardPage)
      : annotationFrameFor(slideIndex, stepIndex);
  final Presentation? presentation;
  final AudienceNavigation navigation;
  final SlidePosition furthest;
  final int lesson;
  SlidePosition get position => (slideIndex: slideIndex, stepIndex: stepIndex);
  bool get isWhiteboardOnly =>
      presentation != null && presentation!.slides.isEmpty;

  Iterable<int> audienceSteps(int index) sync* {
    final deck = presentation;
    if (status != PresentationStatus.presenting ||
        isBlack ||
        deck == null ||
        deck.slides.isEmpty ||
        index < 0 ||
        index >= deck.slides.length ||
        deck.slides[index].hidden) {
      return;
    }
    if (navigation == AudienceNavigation.live) {
      if (index == slideIndex) yield stepIndex;
      return;
    }
    if (navigation == AudienceNavigation.review &&
        index > furthest.slideIndex) {
      return;
    }
    final frames = deck.slides[index].frames;
    final count =
        navigation == AudienceNavigation.review && index == furthest.slideIndex
        ? furthest.stepIndex + 1
        : frames.length;
    for (var i = 0; i < count; i++) {
      yield i;
    }
  }

  Slide? get currentSlide {
    final deck = presentation;
    if (deck == null ||
        deck.slides.isEmpty ||
        slideIndex < 0 ||
        slideIndex >= deck.slides.length) {
      return null;
    }
    return deck.slides[slideIndex];
  }

  SlideFrame? get currentFrame {
    final slide = currentSlide;
    if (slide == null || stepIndex < 0 || stepIndex >= slide.frames.length) {
      return null;
    }
    return slide.frames[stepIndex];
  }

  ({int slideIndex, int stepIndex})? get nextPosition {
    final deck = presentation;
    final slide = currentSlide;
    if (deck == null || slide == null || isWhiteboard) return null;
    if (!slide.hidden && stepIndex + 1 < slide.frames.length) {
      return (slideIndex: slideIndex, stepIndex: stepIndex + 1);
    }
    for (var i = slideIndex + 1; i < deck.slides.length; i++) {
      if (!deck.slides[i].hidden) {
        return (slideIndex: i, stepIndex: 0);
      }
    }
    return null;
  }

  ({int slideIndex, int stepIndex})? get previousPosition {
    final deck = presentation;
    if (deck == null || deck.slides.isEmpty || isWhiteboard) return null;
    final slide = currentSlide;
    if (slide != null && !slide.hidden && stepIndex > 0) {
      return (slideIndex: slideIndex, stepIndex: stepIndex - 1);
    }
    for (var i = slideIndex - 1; i >= 0; i--) {
      if (i < deck.slides.length && !deck.slides[i].hidden) {
        return (slideIndex: i, stepIndex: deck.slides[i].frames.length - 1);
      }
    }
    return null;
  }

  List<SlideFrame> get neighbors => [
    for (final position in [previousPosition, nextPosition])
      if (position != null)
        presentation!.slides[position.slideIndex].frames[position.stepIndex],
  ];

  String get positionLabel {
    if (isWhiteboard || (presentation?.slides.isEmpty ?? true)) {
      return 'Quadro branco';
    }
    return 'Slide ${slideIndex + 1} de ${presentation?.slides.length ?? 0}'
        '${(currentSlide?.frames.length ?? 1) > 1 ? ' · Etapa $stepIndex de ${currentSlide!.frames.length - 1}' : ''}';
  }
}

class NetworkAddress {
  const NetworkAddress(this.name, this.address);
  final String name;
  final String address;
  @override
  String toString() => '$name · $address';
}

class ImportProgress {
  const ImportProgress(
    this.completed,
    this.total, {
    this.stage = 'Preparando imagens',
    this.detail,
    this.notice,
    this.showElapsed = false,
  });
  final int completed;
  final int total;
  final String stage;
  final String? detail;
  final String? notice;
  final bool showElapsed;
  double? get fraction => total == 0 ? null : completed / total;
}

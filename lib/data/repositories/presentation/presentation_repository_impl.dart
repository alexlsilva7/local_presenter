import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:result_dart/result_dart.dart';

import '../../../core/exceptions/app_exception.dart';
import '../../../domain/entities/laser.dart';
import '../../../domain/entities/audience_navigation.dart';
import '../../../domain/entities/presentation.dart';
import '../../../domain/entities/pptx_import.dart';
import '../../../domain/entities/slide_annotation.dart';
import '../../services/import/slide_import_service.dart';
import 'classroom_tools.dart';
import 'presentation_repository.dart';
import 'presentation_annotations.dart';

class PresentationRepositoryImpl extends ChangeNotifier
    implements PresentationRepository {
  PresentationRepositoryImpl(this._importer, {ClassroomTools? classroom})
    : classroom = classroom ?? ClassroomTools();
  final SlideImportService _importer;
  final String _instance =
      '${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 32)}';
  Presentation? _presentation;
  int _revision = 0;
  int _index = 0;
  int _step = 0;
  int _lesson = 0;
  var _navigation = AudienceNavigation.live;
  SlidePosition _furthest = (slideIndex: 0, stepIndex: 0);
  bool _whiteboard = false;
  int _whiteboardPage = 0;
  int _whiteboardPageCount = 1;
  WhiteboardBackground _whiteboardBackground = WhiteboardBackground.plain;
  final Map<int, SlideFrame> _whiteboardImages = {};

  @override
  bool get hasWhiteboardImages => _whiteboardImages.isNotEmpty;

  @override
  ({SlideFrame? image, WhiteboardImagePlacement placement})
  whiteboardPageContent(int page) => (
    image: _whiteboardImages[page],
    placement:
        _whiteboardImagePlacements[page] ?? const WhiteboardImagePlacement(),
  );
  final Map<int, WhiteboardImagePlacement> _whiteboardImagePlacements = {};
  bool _keepAnnotationsAcrossSteps = true;
  bool _allowSlideDownload = true;
  bool _black = false;
  bool _importing = false;
  PresentationStatus _status = PresentationStatus.waiting;
  @override
  final annotations = PresentationAnnotations();
  @override
  final ClassroomTools classroom;
  final _laser = ValueNotifier<LaserMark?>(null);
  LaserMark? _queuedLaser;
  int _lastStroke = 0;
  int? _activeStroke;
  Timer? _laserInterval;

  @override
  ValueListenable<LaserMark?> get laser => _laser;

  @override
  void setLaser(
    LaserPoint? point, {
    LaserAppearance appearance = defaultLaserAppearance,
    bool tracing = false,
  }) {
    if (point == null) {
      _laserInterval?.cancel();
      _laserInterval = null;
      _queuedLaser = null;
      _activeStroke = null;
      _laser.value = null;
      return;
    }
    if (!_status.isActive ||
        _black ||
        !(point.x >= 0 && point.x <= 1 && point.y >= 0 && point.y <= 1)) {
      return;
    }
    final previousStroke = _activeStroke;
    _activeStroke = tracing ? (_activeStroke ?? ++_lastStroke) : null;
    final mark = LaserMark(
      x: point.x,
      y: point.y,
      appearance: appearance,
      stroke: _activeStroke ?? previousStroke,
    );
    if (previousStroke != _activeStroke) {
      _laserInterval?.cancel();
      _laserInterval = null;
      _queuedLaser = null;
      // Keep the old ID on the release coordinate to finish that stroke.
      _publishLaser(mark);
    } else if (_laserInterval != null) {
      _queuedLaser = mark;
    } else {
      _publishLaser(mark);
    }
  }

  void _publishLaser(LaserMark mark) {
    if (mark == _laser.value) return;
    _laserInterval = Timer(const Duration(milliseconds: 33), () {
      _laserInterval = null;
      final pending = _queuedLaser;
      _queuedLaser = null;
      if (pending != null) _publishLaser(pending);
    });
    _laser.value = mark;
  }

  @override
  PresentationSnapshot get snapshot => PresentationSnapshot(
    instance: _instance,
    revision: _revision,
    status: _status,
    slideIndex: _index,
    stepIndex: _step,
    isBlack: _black,
    isWhiteboard: _whiteboard,
    whiteboardPage: _whiteboardPage,
    whiteboardPageCount: _whiteboardPageCount,
    whiteboardBackground: _whiteboardBackground,
    whiteboardImage: _whiteboardImages[_whiteboardPage],
    whiteboardImagePlacement:
        _whiteboardImagePlacements[_whiteboardPage] ??
        const WhiteboardImagePlacement(),
    keepAnnotationsAcrossSteps: _keepAnnotationsAcrossSteps,
    allowSlideDownload: _allowSlideDownload,
    presentation: _presentation,
    navigation: _navigation,
    furthest: _furthest,
    lesson: _lesson,
  );
  late PresentationSnapshot _audienceSnapshot = PresentationSnapshot(
    instance: _instance,
    revision: 0,
    status: PresentationStatus.waiting,
    slideIndex: 0,
    isBlack: false,
  );

  @override
  PresentationSnapshot get audienceSnapshot => _audienceSnapshot;

  void _emit({bool publish = true}) {
    annotations.cancelPreview(publish: false);
    snapshot.currentFrame?.preparation?.prioritize();
    final position = (slideIndex: _index, stepIndex: _step);
    if (_status == PresentationStatus.presenting &&
        !_black &&
        compareSlidePositions(position, _furthest) > 0) {
      _furthest = position;
    }
    _revision++;
    if (publish && _status != PresentationStatus.local) {
      _audienceSnapshot = snapshot;
    }
    setLaser(null);
    notifyListeners();
  }

  @override
  AsyncResult<List<String>> chooseFiles() async {
    try {
      return Success(await _importer.chooseFiles());
    } on Exception catch (error) {
      return Failure(error);
    }
  }

  Future<Result<Presentation>> _load(
    Future<Presentation> Function() load, {
    required bool presentLocally,
  }) async {
    if (_importing) {
      return const Failure(
        AppException('Uma importação já está em andamento.'),
      );
    }
    _importing = true;
    try {
      final result = await load();
      final newLesson = !_status.isActive;
      annotations.reset();
      _presentation = result;
      _index = 0;
      _step = 0;
      _whiteboard = false;
      _whiteboardPage = 0;
      _whiteboardPageCount = 1;
      _whiteboardImages.clear();
      _whiteboardImagePlacements.clear();
      _black = false;
      if (_status != PresentationStatus.presenting) {
        _status = presentLocally
            ? PresentationStatus.local
            : PresentationStatus.waiting;
      }
      _furthest = (slideIndex: 0, stepIndex: 0);
      if (newLesson) classroom.lessonClock.beginLesson();
      _emit();
      // Previous files remain available until close: in-flight HTTP readers may still use them.
      return Success(result);
    } on ImportCancelled {
      return const Failure(AppException('Importação cancelada.'));
    } on Exception catch (error) {
      return Failure(error);
    } finally {
      _importing = false;
    }
  }

  @override
  AsyncResult<Presentation> importFiles(
    List<String> paths,
    void Function(ImportProgress) progress, {
    PptxImportMode mode = PptxImportMode.preserveSteps,
    bool presentLocally = false,
  }) => _load(
    () => _importer.importFiles(paths, progress, mode: mode),
    presentLocally: presentLocally,
  );

  @override
  AsyncResult<Presentation> loadDemo(
    void Function(ImportProgress) progress, {
    bool presentLocally = false,
  }) => _load(() => _importer.demo(progress), presentLocally: presentLocally);

  @override
  void startWhiteboard({bool presentLocally = true}) {
    if (_importing) return;
    annotations.reset();
    _presentation = Presentation(
      version: 'whiteboard_${DateTime.now().microsecondsSinceEpoch}',
      title: 'Quadro branco',
      directory: '',
      slides: const [],
    );
    _index = 0;
    _step = 0;
    _whiteboard = true;
    _whiteboardPage = 0;
    _whiteboardPageCount = 1;
    _whiteboardImages.clear();
    _whiteboardImagePlacements.clear();
    _black = false;
    if (_status != PresentationStatus.presenting) {
      _status = presentLocally
          ? PresentationStatus.local
          : PresentationStatus.waiting;
    }
    _furthest = (slideIndex: 0, stepIndex: 0);
    classroom.lessonClock.beginLesson();
    _emit();
  }

  @override
  void cancelImport() => _importer.cancel();
  @override
  void selectSlide(int index) {
    if (_whiteboard ||
        _presentation == null ||
        index < 0 ||
        index >= _presentation!.slides.length) {
      return;
    }
    _index = index;
    _step = 0;
    _emit();
  }

  @override
  void next() => _move(snapshot.nextPosition);
  @override
  void previous() => _move(snapshot.previousPosition);
  void _move(({int slideIndex, int stepIndex})? position) {
    if (position == null) return;
    _index = position.slideIndex;
    _step = position.stepIndex;
    _emit();
  }

  @override
  void reorder(int from, int to) {
    final deck = _presentation;
    if (deck == null ||
        _status == PresentationStatus.presenting ||
        from < 0 ||
        to < 0 ||
        from >= deck.slides.length ||
        to >= deck.slides.length) {
      return;
    }
    final slides = deck.slides.toList();
    final selected = slides[_index];
    slides.insert(to, slides.removeAt(from));
    _presentation = Presentation(
      version: deck.version,
      title: deck.title,
      directory: deck.directory,
      slides: List.unmodifiable(slides),
      isStaticPptx: deck.isStaticPptx,
    );
    _index = slides.indexOf(selected);
    _emit();
  }

  int _firstVisibleSlideIndex(Presentation deck) {
    for (var i = 0; i < deck.slides.length; i++) {
      if (!deck.slides[i].hidden) return i;
    }
    return 0;
  }

  @override
  void waitForStart() {
    if (_presentation == null || _status == PresentationStatus.waiting) return;
    _status = PresentationStatus.waiting;
    final startIdx = _firstVisibleSlideIndex(_presentation!);
    _furthest = (slideIndex: startIdx, stepIndex: 0);
    _index = startIdx;
    _step = 0;
    _whiteboard = _presentation!.slides.isEmpty;
    _whiteboardPage = 0;
    _whiteboardPageCount = 1;
    _whiteboardImages.clear();
    _whiteboardImagePlacements.clear();
    _black = false;
    _emit();
  }

  @override
  void setNavigation(AudienceNavigation navigation) {
    if (_navigation == navigation) {
      return;
    }
    _navigation = navigation;
    _emit();
  }

  @override
  void setAllowSlideDownload(bool allow) {
    if (_allowSlideDownload == allow) return;
    _allowSlideDownload = allow;
    _emit();
  }

  @override
  void start() {
    if (_presentation == null) return;
    annotations.reset();
    _lesson++;
    final startIdx = _firstVisibleSlideIndex(_presentation!);
    _furthest = (slideIndex: startIdx, stepIndex: 0);
    _status = PresentationStatus.presenting;
    _index = startIdx;
    _step = 0;
    _whiteboard = _presentation!.slides.isEmpty;
    _whiteboardPage = 0;
    _whiteboardPageCount = 1;
    _whiteboardImages.clear();
    _whiteboardImagePlacements.clear();
    _black = false;
    classroom.lessonClock.beginLesson();
    _emit();
  }

  @override
  void shareCurrentPosition() {
    if (_status != PresentationStatus.local) return;
    _lesson++;
    _furthest = (slideIndex: _index, stepIndex: _step);
    _status = PresentationStatus.presenting;
    _emit();
  }

  @override
  void returnToLocal() {
    if (_status != PresentationStatus.presenting) return;
    _status = PresentationStatus.local;
    _audienceSnapshot = PresentationSnapshot(
      instance: _instance,
      revision: _revision + 1,
      status: PresentationStatus.ended,
      slideIndex: 0,
      isBlack: false,
    );
    _emit();
  }

  @override
  void toggleWhiteboard() {
    if (!_status.isActive || _black) return;
    if (_presentation?.slides.isEmpty == true) return;
    _whiteboard = !_whiteboard;
    _emit();
  }

  @override
  void addWhiteboardPage() {
    if (!_status.isActive || _black) return;
    _whiteboardPage = _whiteboardPageCount;
    _whiteboardPageCount++;
    _emit();
  }

  @override
  void selectWhiteboardPage(int page) {
    if (!_status.isActive ||
        _black ||
        page < 0 ||
        page >= _whiteboardPageCount ||
        page == _whiteboardPage) {
      return;
    }
    _whiteboardPage = page;
    _emit();
  }

  @override
  void nextWhiteboardPage() {
    if (_whiteboardPage + 1 < _whiteboardPageCount) {
      selectWhiteboardPage(_whiteboardPage + 1);
    }
  }

  @override
  void previousWhiteboardPage() {
    if (_whiteboardPage > 0) {
      selectWhiteboardPage(_whiteboardPage - 1);
    }
  }

  @override
  void setWhiteboardBackground(WhiteboardBackground background) {
    if (_whiteboardBackground == background) return;
    _whiteboardBackground = background;
    _emit();
  }

  @override
  Future<void> pasteImageToWhiteboard(Uint8List bytes) async {
    final deck = _presentation;
    if (deck == null || !_status.isActive || _black) return;
    final page = _whiteboardPage;
    final slide = await _importer.saveImageBytes(
      deck.directory,
      bytes,
      fileName: 'wb_paste_${DateTime.now().microsecondsSinceEpoch}.png',
      title: 'Recorte colado',
    );
    if (_presentation?.version != deck.version) return;
    _whiteboardImages[page] = slide;
    _whiteboardImagePlacements[page] = const WhiteboardImagePlacement();
    _emit();
  }

  @override
  void setWhiteboardImagePlacement(WhiteboardImagePlacement placement) {
    if (!_status.isActive || _black) return;
    final clamped = placement.clamped();
    final current =
        _whiteboardImagePlacements[_whiteboardPage] ??
        const WhiteboardImagePlacement();
    if (current == clamped) return;
    _whiteboardImagePlacements[_whiteboardPage] = clamped;
    _emit();
  }

  @override
  void clearWhiteboardImage() {
    final removedImage = _whiteboardImages.remove(_whiteboardPage);
    final removedPlacement = _whiteboardImagePlacements.remove(_whiteboardPage);
    if (removedImage == null && removedPlacement == null) return;
    _emit();
  }

  @override
  void toggleSlideHidden(int index) {
    final deck = _presentation;
    if (deck == null ||
        _status == PresentationStatus.presenting ||
        index < 0 ||
        index >= deck.slides.length) {
      return;
    }
    final current = deck.slides[index];
    if (!current.hidden) {
      final visibleCount = deck.slides.where((s) => !s.hidden).length;
      if (visibleCount <= 1) return;
    }
    final slides = deck.slides.toList();
    slides[index] = current.copyWith(hidden: !current.hidden);
    _presentation = Presentation(
      version: deck.version,
      title: deck.title,
      directory: deck.directory,
      slides: List.unmodifiable(slides),
      isStaticPptx: deck.isStaticPptx,
    );
    if (slides[_index].hidden) {
      var nextIdx = -1;
      for (var d = 1; d < slides.length; d++) {
        if (_index + d < slides.length && !slides[_index + d].hidden) {
          nextIdx = _index + d;
          break;
        }
        if (_index - d >= 0 && !slides[_index - d].hidden) {
          nextIdx = _index - d;
          break;
        }
      }
      if (nextIdx >= 0) {
        _index = nextIdx;
        _step = 0;
      }
    }
    _emit();
  }

  @override
  Future<void> insertBlankSlide(int afterIndex) async {
    final deck = _presentation;
    if (deck == null || _status == PresentationStatus.presenting) return;
    final slide = await _importer.createBlankSlide(
      deck.directory,
      fileName: 'blank_${DateTime.now().microsecondsSinceEpoch}.png',
    );
    final latest = _presentation;
    if (latest == null ||
        latest.version != deck.version ||
        _status == PresentationStatus.presenting) {
      return;
    }
    final slides = latest.slides.toList();
    final insertPos = (afterIndex + 1).clamp(0, slides.length);
    slides.insert(insertPos, slide.copyWith(removable: true));
    _presentation = Presentation(
      version: latest.version,
      title: latest.title,
      directory: latest.directory,
      slides: List.unmodifiable(slides),
      isStaticPptx: latest.isStaticPptx,
    );
    if (latest.slides.isEmpty) {
      _index = 0;
      _step = 0;
    } else if (insertPos <= _index) {
      _index++;
    }
    _emit();
  }

  @override
  Future<void> insertPastedSlide(Uint8List bytes, {int? afterIndex}) async {
    final deck = _presentation;
    if (deck == null || !_status.isActive) return;
    final slide = await _importer.saveImageBytes(
      deck.directory,
      bytes,
      fileName: 'paste_${DateTime.now().microsecondsSinceEpoch}.png',
      title: 'Recorte colado',
    );
    final latest = _presentation;
    if (latest == null || latest.version != deck.version || !_status.isActive) {
      return;
    }
    final slides = latest.slides.toList();
    final insertPos = slides.isEmpty
        ? 0
        : ((afterIndex ?? _index) + 1).clamp(0, slides.length);
    slides.insert(insertPos, slide.copyWith(removable: true));
    _presentation = Presentation(
      version: latest.version,
      title: latest.title,
      directory: latest.directory,
      slides: List.unmodifiable(slides),
      isStaticPptx: latest.isStaticPptx,
    );
    if (latest.slides.isNotEmpty && insertPos <= _furthest.slideIndex) {
      _furthest = (
        slideIndex: _furthest.slideIndex + 1,
        stepIndex: _furthest.stepIndex,
      );
    }
    _index = insertPos;
    _step = 0;
    _whiteboard = false;
    _black = false;
    _emit();
  }

  @override
  void removeSlide(int index) {
    final deck = _presentation;
    if (deck == null ||
        index < 0 ||
        index >= deck.slides.length ||
        !deck.slides[index].removable ||
        deck.slides.length <= 1) {
      return;
    }
    final slides = deck.slides.toList()..removeAt(index);
    if (slides.every((s) => s.hidden)) return;
    _presentation = Presentation(
      version: deck.version,
      title: deck.title,
      directory: deck.directory,
      slides: List.unmodifiable(slides),
      isStaticPptx: deck.isStaticPptx,
    );
    if (index < _index) {
      _index--;
    } else if (index == _index) {
      _index = _index.clamp(0, slides.length - 1);
      _step = 0;
    }
    if (slides[_index].hidden) {
      var nextIdx = -1;
      for (var d = 1; d < slides.length; d++) {
        if (_index + d < slides.length && !slides[_index + d].hidden) {
          nextIdx = _index + d;
          break;
        }
        if (_index - d >= 0 && !slides[_index - d].hidden) {
          nextIdx = _index - d;
          break;
        }
      }
      if (nextIdx >= 0) {
        _index = nextIdx;
        _step = 0;
      }
    }
    if (_step >= slides[_index].frames.length) {
      _step = 0;
    }
    if (index < _furthest.slideIndex) {
      _furthest = (
        slideIndex: _furthest.slideIndex - 1,
        stepIndex: _furthest.stepIndex,
      );
    } else if (index == _furthest.slideIndex) {
      final clampedSlide = _furthest.slideIndex.clamp(0, slides.length - 1);
      final clampedStep = _furthest.stepIndex.clamp(
        0,
        slides[clampedSlide].frames.length - 1,
      );
      _furthest = (slideIndex: clampedSlide, stepIndex: clampedStep);
    }
    if (_furthest.slideIndex >= slides.length) {
      final lastIdx = slides.length - 1;
      _furthest = (
        slideIndex: lastIdx,
        stepIndex: slides[lastIdx].frames.length - 1,
      );
    }
    _emit();
  }

  @override
  void setKeepAnnotationsAcrossSteps(bool value) {
    if (_keepAnnotationsAcrossSteps == value) return;
    _keepAnnotationsAcrossSteps = value;
    _emit();
  }

  @override
  void toggleBlack() {
    if (!_status.isActive) return;
    _black = !_black;
    _emit();
  }

  @override
  void end() {
    annotations.reset();
    classroom.reset();
    final wasLocal = _status == PresentationStatus.local;
    _status = PresentationStatus.ended;
    classroom.lessonClock.setRunning(false);
    _whiteboard = false;
    _whiteboardPage = 0;
    _whiteboardPageCount = 1;
    _whiteboardImages.clear();
    _whiteboardImagePlacements.clear();
    _black = false;
    _emit(publish: !wasLocal);
  }

  @override
  Future<void> close() async {
    await _importer.close();
    _laserInterval?.cancel();
    _laser.dispose();
    annotations.dispose();
    classroom.dispose();
    dispose();
  }
}

import 'audience_navigation.dart';
import 'appearance_theme.dart';
import 'classroom_tools.dart';
import 'slide_annotation.dart';

class ViewerFrame {
  const ViewerFrame({
    required this.url,
    required this.width,
    required this.height,
  });
  final String url;
  final int width, height;
}

class ViewerSlide extends ViewerFrame {
  const ViewerSlide({
    required super.url,
    required this.title,
    required super.width,
    required super.height,
    this.steps = const [],
    this.firstStep = 0,
    this.totalSteps,
  });
  final String title;
  final List<ViewerFrame> steps;
  final int firstStep;
  final int? totalSteps;
  List<ViewerFrame> get frames => steps.isEmpty ? [this] : steps;
  int get stepCount => totalSteps ?? frames.length;
  int get lastStep => firstStep + frames.length - 1;
  ViewerFrame? frameAt(int step) =>
      step >= firstStep && step <= lastStep ? frames[step - firstStep] : null;
}

class ViewerSnapshot {
  const ViewerSnapshot({
    required this.instance,
    required this.revision,
    required this.status,
    required this.isBlack,
    required this.slideIndex,
    required this.title,
    required this.version,
    required this.slides,
    this.isWhiteboard = false,
    this.whiteboardPage = 0,
    this.whiteboardPageCount = 1,
    this.whiteboardBackground = WhiteboardBackground.plain,
    this.whiteboardImage,
    this.whiteboardImagePlacement = const WhiteboardImagePlacement(),
    this.allowSlideDownload = true,
    this.stepIndex = 0,
    this.navigation = AudienceNavigation.live,
    this.lesson = 0,
    this.preload = const [],
    this.appearance = AppearanceTheme.standard,
    this.classroom = ClassroomSnapshot.empty,
  });
  final String instance, status, title, version;
  final int revision, slideIndex;
  final int stepIndex;
  final bool isBlack, isWhiteboard;
  final int whiteboardPage;
  final int whiteboardPageCount;
  final WhiteboardBackground whiteboardBackground;
  final ViewerFrame? whiteboardImage;
  final WhiteboardImagePlacement whiteboardImagePlacement;
  final bool allowSlideDownload;
  final List<ViewerSlide?> slides;
  final AudienceNavigation navigation;
  final int lesson;
  final List<String> preload;
  final AppearanceTheme appearance;
  final ClassroomSnapshot classroom;
  SlidePosition get position => (slideIndex: slideIndex, stepIndex: stepIndex);
  ViewerSlide? slideAt(int index) =>
      index >= 0 && index < slides.length ? slides[index] : null;
  ViewerSlide? get current => slideAt(slideIndex);
  ViewerFrame? frameAt(SlidePosition position) =>
      slideAt(position.slideIndex)?.frameAt(position.stepIndex);
  ViewerFrame? get currentFrame => frameAt(position);
  String get positionLabel {
    if (isWhiteboard || slides.isEmpty) return 'Quadro branco';
    return 'Slide ${slideIndex + 1} de ${slides.length}'
        '${(current?.stepCount ?? 1) > 1 ? ' · Etapa $stepIndex de ${current!.stepCount - 1}' : ''}';
  }
  SlidePosition? get previousPosition => _adjacent(-1);
  SlidePosition? get nextPosition => _adjacent(1);

  SlidePosition? _adjacent(int direction) {
    final step = stepIndex + direction;
    if (current?.frameAt(step) != null) {
      return (slideIndex: slideIndex, stepIndex: step);
    }
    final index = slideIndex + direction;
    final adjacent = slideAt(index);
    if (adjacent == null) return null;
    return (
      slideIndex: index,
      stepIndex: direction < 0 ? adjacent.lastStep : adjacent.firstStep,
    );
  }

  List<ViewerFrame> get neighbors {
    if (navigation == AudienceNavigation.live) return const [];
    return [
      for (final position in [previousPosition, nextPosition])
        if (position != null) frameAt(position)!,
    ];
  }

  ViewerSnapshot at(SlidePosition position) => ViewerSnapshot(
    instance: instance,
    revision: revision,
    status: status,
    isBlack: isBlack,
    isWhiteboard: isWhiteboard,
    whiteboardPage: whiteboardPage,
    whiteboardPageCount: whiteboardPageCount,
    whiteboardBackground: whiteboardBackground,
    whiteboardImage: whiteboardImage,
    whiteboardImagePlacement: whiteboardImagePlacement,
    allowSlideDownload: allowSlideDownload,
    slideIndex: position.slideIndex,
    stepIndex: position.stepIndex,
    title: title,
    version: version,
    slides: slides,
    navigation: navigation,
    lesson: lesson,
    preload: preload,
    appearance: appearance,
    classroom: classroom,
  );
}

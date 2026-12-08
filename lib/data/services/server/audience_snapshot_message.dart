import '../../../domain/entities/presentation.dart';
import '../../../domain/entities/audience_protocol.dart';

class AudienceSnapshotMessage {
  static Map<String, Object?> encode(PresentationSnapshot snapshot) => {
    'protocolVersion': audienceProtocolVersion,
    'instance': snapshot.instance,
    'revision': snapshot.revision,
    'status': snapshot.status.name,
    'slideIndex': snapshot.slideIndex,
    'stepIndex': snapshot.stepIndex,
    'isBlack': snapshot.isBlack,
    'isWhiteboard': snapshot.isWhiteboard,
    'whiteboardPage': snapshot.whiteboardPage,
    'whiteboardPageCount': snapshot.whiteboardPageCount,
    'whiteboardBackground': snapshot.whiteboardBackground.name,
    if (snapshot.whiteboardImage != null && snapshot.presentation != null)
      'whiteboardImage': _frame(
        snapshot.whiteboardImage!,
        snapshot.presentation!.version,
      ),
    'whiteboardImagePlacement': snapshot.whiteboardImagePlacement.toJson(),
    'allowSlideDownload': snapshot.allowSlideDownload,
    'navigation': snapshot.navigation.name,
    'lesson': snapshot.lesson,
    'preload': [
      for (final position in preloadPositions(snapshot))
        '/slides/${snapshot.presentation!.version}/${snapshot.presentation!.slides[position.slideIndex].frames[position.stepIndex].fileName}',
    ],
    'furthest': snapshot.furthest.slideIndex,
    'furthestStep': snapshot.furthest.stepIndex,
    'presentation': snapshot.presentation == null
        ? null
        : {
            'version': snapshot.presentation!.version,
            'title': snapshot.presentation!.title,
            'isStaticPptx': snapshot.presentation!.isStaticPptx,
            'slideCount': snapshot.presentation!.slides.length,
            'slides': [
              for (var i = 0; i < snapshot.presentation!.slides.length; i++)
                if (snapshot.audienceSteps(i).isNotEmpty)
                  _audienceSlide(snapshot, i, snapshot.presentation!),
            ],
          },
  };

  static List<({int slideIndex, int stepIndex})> preloadPositions(
    PresentationSnapshot snapshot,
  ) {
    final deck = snapshot.presentation;
    if (deck == null ||
        deck.slides.isEmpty ||
        snapshot.slideIndex < 0 ||
        snapshot.slideIndex >= deck.slides.length ||
        snapshot.status != PresentationStatus.presenting ||
        snapshot.isBlack) {
      return const [];
    }
    var slide = snapshot.slideIndex;
    var step = snapshot.stepIndex;
    final positions = <({int slideIndex, int stepIndex})>[];
    while (positions.length < 3) {
      if (!deck.slides[slide].hidden &&
          step + 1 < deck.slides[slide].frames.length) {
        step++;
      } else {
        var nextSlide = slide + 1;
        while (nextSlide < deck.slides.length &&
            deck.slides[nextSlide].hidden) {
          nextSlide++;
        }
        if (nextSlide < deck.slides.length) {
          slide = nextSlide;
          step = 0;
        } else {
          break;
        }
      }
      positions.add((slideIndex: slide, stepIndex: step));
    }
    return positions;
  }

  static bool allowsFrame(PresentationSnapshot snapshot, int slide, int step) =>
      snapshot.audienceSteps(slide).contains(step) ||
      preloadPositions(snapshot).contains((slideIndex: slide, stepIndex: step));

  static Map<String, Object> _audienceSlide(
    PresentationSnapshot snapshot,
    int index,
    Presentation deck,
  ) {
    final slide = deck.slides[index];
    final frames = slide.frames;
    final steps = snapshot.audienceSteps(index);
    final first = steps.first;
    return {
      ..._frame(
        frames[index == snapshot.slideIndex ? snapshot.stepIndex : first],
        deck.version,
      ),
      'title': slide.title,
      'index': index,
      'firstStep': first,
      'stepCount': frames.length,
      'frames': [for (final step in steps) _frame(frames[step], deck.version)],
    };
  }

  static Map<String, Object> _frame(SlideFrame frame, String version) => {
    'url': '/slides/$version/${frame.fileName}',
    'width': frame.width,
    'height': frame.height,
  };
}

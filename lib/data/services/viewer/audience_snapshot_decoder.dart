import '../../../domain/entities/audience_navigation.dart';
import '../../../domain/entities/appearance_theme.dart';
import '../../../domain/entities/audience_protocol.dart';
import '../../../domain/entities/classroom_tools.dart';
import '../../../domain/entities/slide_annotation.dart';
import '../../../domain/entities/viewer_snapshot.dart';

class AudienceSnapshotDecoder {
  static String _url(Object? value) {
    if (value is! String ||
        !value.startsWith('/slides/') ||
        value.contains('..')) {
      throw const FormatException('URL de slide inválida.');
    }
    return value;
  }

  static ViewerFrame _frame(Map<String, dynamic> json) {
    final url = _url(json['url']);
    final width = json['width'] as int, height = json['height'] as int;
    if (width <= 0 || height <= 0) {
      throw const FormatException('Imagem de slide inválida.');
    }
    return ViewerFrame(url: url, width: width, height: height);
  }

  static ViewerSnapshot decode(Map<String, dynamic> json) {
    validateAudienceProtocolVersion(json);
    final deck = json['presentation'] as Map<String, dynamic>?;
    final items = deck?['slides'] as List? ?? [];
    final slides = List<ViewerSlide?>.filled(
      deck?['slideCount'] as int? ?? items.length,
      null,
    );
    for (final (offset, item) in items.indexed) {
      final s = item as Map<String, dynamic>;
      final index = s['index'] as int? ?? offset;
      final initial = _frame(s);
      final frames = s['frames'] as List?;
      final firstStep = s['firstStep'] as int? ?? 0;
      final stepCount = s['stepCount'] as int? ?? frames?.length ?? 1;
      if (index < 0 ||
          index >= slides.length ||
          slides[index] != null ||
          firstStep < 0 ||
          frames?.isEmpty == true ||
          firstStep + (frames?.length ?? 1) > stepCount) {
        throw const FormatException('Posição de slide inválida.');
      }
      slides[index] = ViewerSlide(
        url: initial.url,
        title: s['title'] as String,
        width: initial.width,
        height: initial.height,
        firstStep: firstStep,
        totalSteps: stepCount,
        steps: List.unmodifiable(
          frames?.map((f) => _frame(f as Map<String, dynamic>)) ?? [initial],
        ),
      );
    }
    final index = json['slideIndex'] as int;
    if (index < 0 || (slides.isNotEmpty && index >= slides.length)) {
      throw const FormatException('Índice inválido.');
    }
    final status = json['status'] as String;
    final isBlack = json['isBlack'] as bool;
    final step = json['stepIndex'] as int? ?? 0;
    if (step < 0 ||
        (status == 'presenting' &&
            !isBlack &&
            slides.isNotEmpty &&
            slides[index]?.frameAt(step) == null)) {
      throw const FormatException('Etapa inválida.');
    }
    if (!['waiting', 'presenting', 'ended'].contains(status)) {
      throw const FormatException('Estado inválido.');
    }
    return ViewerSnapshot(
      instance: json['instance'] as String,
      revision: json['revision'] as int,
      status: status,
      isBlack: isBlack,
      isWhiteboard: json['isWhiteboard'] as bool? ?? false,
      whiteboardPage: json['whiteboardPage'] as int? ?? 0,
      whiteboardPageCount: json['whiteboardPageCount'] as int? ?? 1,
      whiteboardBackground: WhiteboardBackground.fromId(
        json['whiteboardBackground'],
      ),
      whiteboardImage: json['whiteboardImage'] is Map<String, dynamic>
          ? _frame(json['whiteboardImage'] as Map<String, dynamic>)
          : null,
      whiteboardImagePlacement: WhiteboardImagePlacement.fromJson(
        json['whiteboardImagePlacement'],
      ),
      allowSlideDownload: json['allowSlideDownload'] as bool? ?? true,
      slideIndex: index,
      stepIndex: step,
      title: deck?['title'] as String? ?? '',
      version: deck?['version'] as String? ?? '',
      slides: List.unmodifiable(slides),
      navigation: AudienceNavigation.values.byName(
        json['navigation'] as String? ?? 'live',
      ),
      lesson: json['lesson'] as int? ?? 0,
      appearance: AppearanceTheme.fromId(json['appearance']),
      classroom: status == 'presenting'
          ? ClassroomSnapshot.fromJson(json['classroom'])
          : ClassroomSnapshot.empty,
      preload: List.unmodifiable((json['preload'] as List? ?? []).map(_url)),
    );
  }
}

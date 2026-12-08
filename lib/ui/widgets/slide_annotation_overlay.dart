import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/entities/slide_annotation.dart';
import 'laser_overlay.dart' show slideImageRect;

double annotationTextSize(
  Size size, [
  AnnotationStrokeWidth width = AnnotationStrokeWidth.medium,
  AnnotationTextSize? textSize,
]) =>
    size.shortestSide *
    .06 *
    (textSize?.factor ?? (0.85 + 0.15 * width.factor));

class SlideAnnotationOverlay extends StatelessWidget {
  const SlideAnnotationOverlay({
    super.key,
    required this.slideSize,
    required this.marks,
    this.selected,
    this.exposeTextSemantics = false,
  });

  final Size slideSize;
  final List<SlideAnnotation> marks;
  final SlideAnnotation? selected;
  final bool exposeTextSemantics;

  @override
  Widget build(BuildContext context) {
    final paint = CustomPaint(
      painter: SlideAnnotationPainter(slideSize, marks, selected: selected),
      size: Size.infinite,
    );
    final textMarks = exposeTextSemantics
        ? [
            for (final mark in marks)
              if (mark.tool == AnnotationTool.text) mark,
          ]
        : const <SlideAnnotation>[];
    if (textMarks.isEmpty) {
      return IgnorePointer(child: paint);
    }
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final image = slideImageRect(slideSize, constraints.biggest);
          if (image.isEmpty) return paint;
          return Stack(
            fit: StackFit.expand,
            children: [
              paint,
              for (final mark in textMarks) _buildTextSemantics(mark, image),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTextSemantics(SlideAnnotation mark, Rect image) {
    final geometry = AnnotationGeometry(mark, image.size);
    final bounds = geometry.bounds;
    geometry.text?.dispose();
    return Positioned(
      left: image.left + bounds.left,
      top: image.top + bounds.top,
      width: math.max(1.0, bounds.width),
      height: math.max(1.0, bounds.height),
      child: Semantics(
        container: true,
        readOnly: true,
        label: 'Anotação de texto: ${mark.text}',
        child: const SizedBox.expand(),
      ),
    );
  }
}

class SlideAnnotationPainter extends CustomPainter {
  const SlideAnnotationPainter(this.slideSize, this.marks, {this.selected});

  final Size slideSize;
  final List<SlideAnnotation> marks;
  final SlideAnnotation? selected;

  @override
  void paint(Canvas canvas, Size size) {
    final image = slideImageRect(slideSize, size);
    if (image.isEmpty || marks.isEmpty) return;
    canvas.save();
    canvas.clipRect(image);
    canvas.translate(image.left, image.top);
    for (final mark in marks) {
      final geometry = AnnotationGeometry(mark, image.size);
      if (identical(selected, mark)) {
        canvas.drawRect(
          geometry.bounds.inflate(4),
          Paint()
            ..style = PaintingStyle.stroke
            ..color = const Color(0xFF3277DB),
        );
      }
      if (mark.tool == AnnotationTool.text) {
        final label = geometry.text!;
        label.paint(canvas, geometry.anchor);
        label.dispose();
        continue;
      }
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;
      final isHighlighter = mark.tool == AnnotationTool.highlighter;
      final strokeWidth = isHighlighter ? geometry.width * 3.2 : geometry.width;
      final strokeColor = isHighlighter
          ? geometry.color.withValues(alpha: 0.35)
          : geometry.color;
      for (final path in geometry.lines) {
        if (path.length == 1) {
          canvas.drawCircle(
            path.first,
            isHighlighter ? strokeWidth * .5 : geometry.width * .6,
            Paint()..color = strokeColor,
          );
          continue;
        }
        final outline = Path()..addPolygon(path, false);
        if (!isHighlighter) {
          canvas.drawPath(
            outline,
            paint
              ..strokeWidth = geometry.width + 1.5
              ..color = geometry.contrastColor,
          );
        }
        canvas.drawPath(
          outline,
          paint
            ..strokeWidth = strokeWidth
            ..color = strokeColor,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(SlideAnnotationPainter oldDelegate) =>
      oldDelegate.marks != marks ||
      oldDelegate.slideSize != slideSize ||
      oldDelegate.selected != selected;
}

/// Shared drawing and hit-test geometry in pixels inside the fitted slide.
class AnnotationGeometry {
  AnnotationGeometry(this.mark, this.size);

  final SlideAnnotation mark;
  final Size size;
  Color get color => Color(mark.color.argb);
  Color get contrastColor =>
      color.computeLuminance() > .55 ? const Color(0xFF171A19) : Colors.white;

  Rect get bounds {
    final label = text;
    if (label != null) return anchor & label.size;
    return lines
        .expand((path) => path)
        .fold(
          Rect.fromPoints(anchor, anchor),
          (bounds, point) =>
              bounds.expandToInclude(Rect.fromPoints(point, point)),
        );
  }

  double get width =>
      math.max(1.7, size.shortestSide * .007) * mark.strokeWidth.factor;
  late final points = [
    for (final point in mark.points)
      Offset(point.x * size.width, point.y * size.height),
  ];
  Offset get anchor => points.first;

  late final TextPainter? text = mark.tool == AnnotationTool.text
      ? (TextPainter(
          text: TextSpan(
            text: mark.text,
            style: TextStyle(
              color: color,
              fontSize: annotationTextSize(
                size,
                mark.strokeWidth,
                mark.textSize,
              ),
              fontWeight: FontWeight.w700,
              shadows: [
                Shadow(color: contrastColor, blurRadius: 2),
                Shadow(color: contrastColor, offset: const Offset(1, 1)),
              ],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: math.max(1, size.width - anchor.dx)))
      : null;

  late final List<List<Offset>> lines = _paths();

  List<List<Offset>> _paths() {
    if (mark.tool == AnnotationTool.pen ||
        mark.tool == AnnotationTool.highlighter ||
        mark.tool == AnnotationTool.line) {
      return [points];
    }
    final from = anchor;
    final to = points.last;
    final bounds = Rect.fromPoints(from, to);
    final center = bounds.center;
    switch (mark.tool) {
      case AnnotationTool.rectangle:
        return [
          [
            bounds.topLeft,
            bounds.topRight,
            bounds.bottomRight,
            bounds.bottomLeft,
            bounds.topLeft,
          ],
        ];
      case AnnotationTool.ellipse:
        return [
          [
            for (var i = 0; i <= 48; i++)
              center +
                  Offset(
                    math.cos(i * math.pi / 24) * bounds.width / 2,
                    math.sin(i * math.pi / 24) * bounds.height / 2,
                  ),
          ],
        ];
      case AnnotationTool.arrow:
        final delta = to - from;
        final length = delta.distance;
        if (length == 0) {
          return [
            [from],
          ];
        }
        final back =
            delta / length * math.min(length * .45, size.shortestSide * .05);
        final side = Offset(-back.dy, back.dx) * .55;
        return [
          [from, to],
          [to - back + side, to, to - back - side],
        ];
      default:
        return const [];
    }
  }

  bool hits(Offset point) {
    final label = text;
    if (label != null) {
      return (anchor & label.size).inflate(4).contains(point);
    }
    final radius = math.max(
      8.0,
      (mark.tool == AnnotationTool.highlighter ? width * 1.6 : width) + 4,
    );
    return lines.any((path) {
      if (path.length == 1) return (path.first - point).distance <= radius;
      for (var i = 1; i < path.length; i++) {
        final start = path[i - 1];
        final delta = path[i] - start;
        final relative = point - start;
        final lengthSquared = delta.distanceSquared;
        final t = lengthSquared == 0
            ? 0.0
            : ((relative.dx * delta.dx + relative.dy * delta.dy) /
                      lengthSquared)
                  .clamp(0.0, 1.0);
        if ((point - (start + delta * t)).distance <= radius) return true;
      }
      return false;
    });
  }
}

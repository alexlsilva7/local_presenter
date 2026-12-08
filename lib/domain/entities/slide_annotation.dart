import 'package:flutter/services.dart' show LogicalKeyboardKey;

import 'laser.dart' show LaserPoint;

// A separate in-memory annotation surface, never a slide image path.
const whiteboardFrame = 'whiteboard:';

String whiteboardFrameFor(int page) =>
    page <= 0 ? whiteboardFrame : '$whiteboardFrame$page';

bool isWhiteboardFrame(String frame) => frame.startsWith(whiteboardFrame);

enum WhiteboardBackground {
  plain('Branco'),
  grid('Grade'),
  dots('Pontilhado'),
  lined('Pautado'),
  dark('Escuro');

  const WhiteboardBackground(this.label);

  final String label;

  static WhiteboardBackground fromId(Object? value) =>
      values.where((bg) => bg.name == value).firstOrNull ??
      WhiteboardBackground.plain;
}

class WhiteboardImagePlacement {
  const WhiteboardImagePlacement({
    this.x = 0.5,
    this.y = 0.5,
    this.scale = 0.85,
  });

  final double x;
  final double y;
  final double scale;

  WhiteboardImagePlacement copyWith({double? x, double? y, double? scale}) =>
      WhiteboardImagePlacement(
        x: x ?? this.x,
        y: y ?? this.y,
        scale: scale ?? this.scale,
      );

  WhiteboardImagePlacement clamped() => WhiteboardImagePlacement(
    x: x.isFinite ? x.clamp(0.05, 0.95) : 0.5,
    y: y.isFinite ? y.clamp(0.05, 0.95) : 0.5,
    scale: scale.isFinite ? scale.clamp(0.15, 1.0) : 0.85,
  );

  Map<String, Object> toJson() => {'x': x, 'y': y, 'scale': scale};

  static WhiteboardImagePlacement fromJson(Object? value) {
    if (value is! Map) return const WhiteboardImagePlacement();
    final rawX = value['x'];
    final rawY = value['y'];
    final rawScale = value['scale'];
    return WhiteboardImagePlacement(
      x: rawX is num && rawX.isFinite ? rawX.toDouble().clamp(0.05, 0.95) : 0.5,
      y: rawY is num && rawY.isFinite ? rawY.toDouble().clamp(0.05, 0.95) : 0.5,
      scale: rawScale is num && rawScale.isFinite
          ? rawScale.toDouble().clamp(0.15, 1.0)
          : 0.85,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WhiteboardImagePlacement &&
      x == other.x &&
      y == other.y &&
      scale == other.scale;

  @override
  int get hashCode => Object.hash(x, y, scale);
}

enum AnnotationTool {
  cursor('v'),
  rectangle('r'),
  ellipse('o'),
  arrow('a'),
  line('l'),
  pen('p'),
  highlighter('h'),
  text('t'),
  eraser('e');

  const AnnotationTool(this.key);
  final String key;
  int get keyId => key.codeUnitAt(0);

  static bool usesKey(int keyId) =>
      values.any((tool) => tool.keyId == keyId) ||
      keyId == LogicalKeyboardKey.keyW.keyId ||
      keyId == LogicalKeyboardKey.delete.keyId ||
      keyId == LogicalKeyboardKey.backspace.keyId;
}

enum AnnotationColor {
  red('Vermelho', 0xFFC4224B),
  orange('Laranja', 0xFFEB6317),
  yellow('Amarelo', 0xFFFFD54F),
  green('Verde', 0xFF138344),
  blue('Azul', 0xFF2563EB),
  purple('Roxo', 0xFF8B4FD1),
  black('Preto', 0xFF171A19),
  white('Branco', 0xFFFFFFFF);

  const AnnotationColor(this.label, this.argb);

  final String label;
  final int argb;
}

enum AnnotationStrokeWidth {
  thin('Fino', 0.65),
  medium('Médio', 1.0),
  thick('Grosso', 1.75);

  const AnnotationStrokeWidth(this.label, this.factor);

  final String label;
  final double factor;
}

enum AnnotationTextSize {
  small('Pequeno', 0.7),
  medium('Médio', 1.0),
  large('Grande', 1.4),
  extraLarge('Muito grande', 1.8);

  const AnnotationTextSize(this.label, this.factor);

  final String label;
  final double factor;
}

/// Coordinates are relative to the displayed slide, in the range 0–1.
class SlideAnnotation {
  const SlideAnnotation(
    this.tool,
    this.points, {
    this.text = '',
    this.color = AnnotationColor.red,
    this.strokeWidth = AnnotationStrokeWidth.medium,
    this.textSize,
  });

  final AnnotationTool tool;
  final List<LaserPoint> points;
  final String text;
  final AnnotationColor color;
  final AnnotationStrokeWidth strokeWidth;
  final AnnotationTextSize? textSize;

  SlideAnnotation withColor(AnnotationColor color) => SlideAnnotation(
    tool,
    points,
    text: text,
    color: color,
    strokeWidth: strokeWidth,
    textSize: textSize,
  );

  SlideAnnotation withText(String value) => SlideAnnotation(
    tool,
    points,
    text: value,
    color: color,
    strokeWidth: strokeWidth,
    textSize: textSize,
  );

  SlideAnnotation withStrokeWidth(AnnotationStrokeWidth width) =>
      SlideAnnotation(
        tool,
        points,
        text: text,
        color: color,
        strokeWidth: width,
        textSize: textSize,
      );

  SlideAnnotation withTextSize(AnnotationTextSize size) => SlideAnnotation(
    tool,
    points,
    text: text,
    color: color,
    strokeWidth: strokeWidth,
    textSize: size,
  );

  SlideAnnotation translated(double dx, double dy) => SlideAnnotation(
    tool,
    List.unmodifiable([
      for (final point in points)
        (x: (point.x + dx).clamp(0.0, 1.0), y: (point.y + dy).clamp(0.0, 1.0)),
    ]),
    text: text,
    color: color,
    strokeWidth: strokeWidth,
    textSize: textSize,
  );

  Map<String, Object> toJson() => {
    'tool': tool.name,
    'points': [
      for (final point in points) [point.x, point.y],
    ],
    if (text.isNotEmpty) 'text': text,
    if (color != AnnotationColor.red) 'color': color.name,
    if (strokeWidth != AnnotationStrokeWidth.medium) 'width': strokeWidth.name,
    if (tool == AnnotationTool.text && textSize != null)
      'textSize': textSize!.name,
  };

  static SlideAnnotation fromJson(Object? json) {
    if (json is! Map || json['points'] is! List) {
      throw const FormatException('Anotação inválida.');
    }
    final tool = AnnotationTool.values
        .where((tool) => tool.name == json['tool'])
        .firstOrNull;
    final points = <LaserPoint>[];
    for (final point in json['points'] as List) {
      if (point is! List ||
          point.length != 2 ||
          point.any(
            (value) =>
                value is! num || !value.isFinite || value < 0 || value > 1,
          )) {
        throw const FormatException('Coordenada de anotação inválida.');
      }
      points.add((
        x: (point[0] as num).toDouble(),
        y: (point[1] as num).toDouble(),
      ));
    }
    final text = json['text'];
    if (tool == null ||
        tool == AnnotationTool.eraser ||
        tool == AnnotationTool.cursor ||
        points.isEmpty ||
        (tool != AnnotationTool.pen &&
            tool != AnnotationTool.highlighter &&
            tool != AnnotationTool.text &&
            points.length != 2) ||
        (tool == AnnotationTool.text && (text is! String || text.isEmpty))) {
      throw const FormatException('Ferramenta ou traço inválido.');
    }
    return SlideAnnotation(
      tool,
      List.unmodifiable(points),
      text: text is String ? text : '',
      color:
          AnnotationColor.values
              .where((color) => color.name == json['color'])
              .firstOrNull ??
          AnnotationColor.red,
      strokeWidth:
          AnnotationStrokeWidth.values
              .where((width) => width.name == json['width'])
              .firstOrNull ??
          AnnotationStrokeWidth.medium,
      textSize: tool == AnnotationTool.text
          ? AnnotationTextSize.values
                .where((size) => size.name == json['textSize'])
                .firstOrNull
          : null,
    );
  }
}

List<SlideAnnotation> annotationsFromJson(Object? json) => json is List
    ? List.unmodifiable(json.map(SlideAnnotation.fromJson))
    : const [];

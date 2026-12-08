typedef LaserPoint = ({double x, double y});

class LaserMark {
  const LaserMark({
    required this.x,
    required this.y,
    this.appearance = defaultLaserAppearance,
    this.stroke,
  });

  final double x, y;
  final LaserAppearance appearance;

  /// Samples with the same stroke ID are joined while the button is held.
  final int? stroke;

  @override
  bool operator ==(Object other) =>
      other is LaserMark &&
      x == other.x &&
      y == other.y &&
      appearance == other.appearance &&
      stroke == other.stroke;

  @override
  int get hashCode => Object.hash(x, y, appearance, stroke);
}

typedef LaserAppearance = ({
  LaserShape shape,
  LaserColor color,
  LaserSize size,
});

enum LaserShape { dot, arrow, mouse, hand, crosshair, pin, spotlight }

enum LaserColor {
  red(0xFFF32F45),
  lime(0xFFB9F254),
  blue(0xFF65CCFF),
  yellow(0xFFFFD85C),
  pink(0xFFFF86DC),
  white(0xFFFFFFFF);

  const LaserColor(this.argb);
  final int argb;
}

enum LaserSize {
  small(.75),
  normal(1),
  large(1.5);

  const LaserSize(this.factor);
  final double factor;
}

const defaultLaserAppearance = (
  shape: LaserShape.dot,
  color: LaserColor.red,
  size: LaserSize.normal,
);

T _readChoice<T extends Enum>(List<T> choices, Object? name, T fallback) =>
    choices.where((choice) => choice.name == name).firstOrNull ?? fallback;

LaserAppearance laserAppearanceFromJson(Object? value) {
  if (value is! Map) return defaultLaserAppearance;
  return (
    shape: _readChoice(LaserShape.values, value['shape'], LaserShape.dot),
    color: _readChoice(LaserColor.values, value['color'], LaserColor.red),
    size: _readChoice(LaserSize.values, value['size'], LaserSize.normal),
  );
}

Map<String, String> laserAppearanceToJson(LaserAppearance appearance) => {
  'shape': appearance.shape.name,
  'color': appearance.color.name,
  'size': appearance.size.name,
};

Map<String, Object>? laserMarkToJson(LaserMark? mark) => mark == null
    ? null
    : {
        'x': mark.x,
        'y': mark.y,
        'stroke': ?mark.stroke,
        if (mark.appearance != defaultLaserAppearance)
          'appearance': laserAppearanceToJson(mark.appearance),
      };

LaserMark? laserMarkFromJson(Object? value) {
  if (value == null) return null;
  if (value is Map && value['x'] is num && value['y'] is num) {
    final stroke = value['stroke'];
    final point = LaserMark(
      x: (value['x'] as num).toDouble(),
      y: (value['y'] as num).toDouble(),
      appearance: laserAppearanceFromJson(value['appearance']),
      stroke: stroke is int && stroke > 0 ? stroke : null,
    );
    if (point.x >= 0 && point.x <= 1 && point.y >= 0 && point.y <= 1) {
      return point;
    }
  }
  throw const FormatException('Posição de laser inválida.');
}

class LaserUpdate {
  const LaserUpdate(this.instance, this.revision, this.mark);

  factory LaserUpdate.fromJson(Map<String, dynamic> json) => LaserUpdate(
    json['instance'] as String,
    json['revision'] as int,
    laserMarkFromJson(json['point']),
  );

  final String instance;
  final int revision;
  final LaserMark? mark;

  Map<String, Object?> toJson() => {
    'type': 'laser',
    'instance': instance,
    'revision': revision,
    'point': laserMarkToJson(mark),
  };
}

enum LaserMouseButton {
  primary(1),
  secondary(2),
  middle(4),
  back(8),
  forward(16);

  const LaserMouseButton(this.mask);
  final int mask;
}

class LaserShortcut {
  const LaserShortcut.keyboard(int key) : keyId = key, mouseButton = null;
  const LaserShortcut.mouse(LaserMouseButton button)
    : keyId = null,
      mouseButton = button;

  // Flutter's logical key ID for the letter K.
  static const standard = LaserShortcut.keyboard(0x6b);

  final int? keyId;
  final LaserMouseButton? mouseButton;
}

class LaserSettings {
  const LaserSettings({
    this.shortcut = LaserShortcut.standard,
    this.appearance = defaultLaserAppearance,
  });

  final LaserShortcut shortcut;
  final LaserAppearance appearance;
}

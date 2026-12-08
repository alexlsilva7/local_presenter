import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../domain/entities/laser.dart';
import 'laser_trail.dart';

Rect slideImageRect(Size slide, Size available) => Alignment.center.inscribe(
  applyBoxFit(BoxFit.contain, slide, available).destination,
  Offset.zero & available,
);

class LaserOverlay extends StatelessWidget {
  const LaserOverlay({
    super.key,
    required this.position,
    required this.slideSize,
    this.smoothMovement = false,
  });

  final ValueListenable<LaserMark?> position;
  final Size slideSize;
  final bool smoothMovement;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final rect = slideImageRect(slideSize, constraints.biggest);
          return Stack(
            children: [
              Positioned.fromRect(
                rect: rect,
                child: ClipRect(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      LaserTrail(position: position),
                      ValueListenableBuilder(
                        valueListenable: position,
                        builder: (context, mark, _) {
                          if (mark == null || rect.isEmpty) {
                            return const SizedBox();
                          }
                          final target = Offset(mark.x, mark.y);
                          final animate =
                              smoothMovement &&
                              !MediaQuery.disableAnimationsOf(context);
                          if (mark.appearance.shape == LaserShape.spotlight) {
                            final sizeFactor = mark.appearance.size.factor;
                            final color = Color(mark.appearance.color.argb);
                            return animate
                                ? _SpotlightMotion(
                                    target: target,
                                    sizeFactor: sizeFactor,
                                    color: color,
                                  )
                                : _SpotlightOverlay(
                                    center: target,
                                    sizeFactor: sizeFactor,
                                    color: color,
                                  );
                          }
                          final size = _markerSize(mark.appearance);
                          final hotspot = _hotspot(mark.appearance.shape);
                          final marker = LaserMarker(
                            appearance: mark.appearance,
                          );
                          final anchor = animate
                              ? Offset.zero
                              : Offset(
                                  rect.width * target.dx,
                                  rect.height * target.dy,
                                );
                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned(
                                left: anchor.dx - size * hotspot.dx,
                                top: anchor.dy - size * hotspot.dy,
                                child: animate
                                    ? _LaserMotion(
                                        target: target,
                                        imageSize: rect.size,
                                        child: marker,
                                      )
                                    : marker,
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

// Critically damped. A stationary cursor covers 90% of a move in ~100 ms.
const _laserSpring = SpringDescription(
  mass: 1,
  stiffness: 1600,
  damping: 80,
);
const _laserTolerance = Tolerance(distance: .0001, velocity: .005);

void _followSpring(AnimationController axis, double target) {
  // Retain the current velocity when a new network position arrives.
  axis.animateWith(
    SpringSimulation(
      _laserSpring,
      axis.value,
      target,
      axis.velocity,
      tolerance: _laserTolerance,
      snapToEnd: true,
    ),
  );
}

class _LaserMotion extends StatefulWidget {
  const _LaserMotion({
    required this.target,
    required this.imageSize,
    required this.child,
  });

  final Offset target;
  final Size imageSize;
  final Widget child;

  @override
  State<_LaserMotion> createState() => _LaserMotionState();
}

class _LaserMotionState extends State<_LaserMotion>
    with TickerProviderStateMixin {
  // Keep the simulation in slide coordinates so resizing and zooming are immediate.
  late final _x = AnimationController.unbounded(
    vsync: this,
    value: widget.target.dx,
  );
  late final _y = AnimationController.unbounded(
    vsync: this,
    value: widget.target.dy,
  );
  late final _motion = Listenable.merge([_x, _y]);

  @override
  void didUpdateWidget(_LaserMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target.dx != widget.target.dx) {
      _followSpring(_x, widget.target.dx);
    }
    if (oldWidget.target.dy != widget.target.dy) {
      _followSpring(_y, widget.target.dy);
    }
  }

  @override
  void dispose() {
    _x.dispose();
    _y.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _motion,
    builder: (context, child) => Transform.translate(
      offset: Offset(
        widget.imageSize.width * _x.value.clamp(0.0, 1.0),
        widget.imageSize.height * _y.value.clamp(0.0, 1.0),
      ),
      child: child,
    ),
    child: widget.child,
  );
}

class _SpotlightMotion extends StatefulWidget {
  const _SpotlightMotion({
    required this.target,
    required this.sizeFactor,
    required this.color,
  });

  final Offset target;
  final double sizeFactor;
  final Color color;

  @override
  State<_SpotlightMotion> createState() => _SpotlightMotionState();
}

class _SpotlightMotionState extends State<_SpotlightMotion>
    with TickerProviderStateMixin {
  late final _x = AnimationController.unbounded(
    vsync: this,
    value: widget.target.dx,
  );
  late final _y = AnimationController.unbounded(
    vsync: this,
    value: widget.target.dy,
  );
  late final _motion = Listenable.merge([_x, _y]);

  @override
  void didUpdateWidget(_SpotlightMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target.dx != widget.target.dx) {
      _followSpring(_x, widget.target.dx);
    }
    if (oldWidget.target.dy != widget.target.dy) {
      _followSpring(_y, widget.target.dy);
    }
  }

  @override
  void dispose() {
    _x.dispose();
    _y.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _motion,
    builder: (context, _) => _SpotlightOverlay(
      center: Offset(_x.value.clamp(0.0, 1.0), _y.value.clamp(0.0, 1.0)),
      sizeFactor: widget.sizeFactor,
      color: widget.color,
    ),
  );
}

class _SpotlightOverlay extends StatelessWidget {
  const _SpotlightOverlay({
    required this.center,
    required this.sizeFactor,
    required this.color,
  });

  final Offset center;
  final double sizeFactor;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _SpotlightPainter(
      center: center,
      sizeFactor: sizeFactor,
      color: color,
    ),
    size: Size.infinite,
  );
}

class _SpotlightPainter extends CustomPainter {
  const _SpotlightPainter({
    required this.center,
    required this.sizeFactor,
    required this.color,
  });

  final Offset center;
  final double sizeFactor;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final spotlightCenter = Offset(
      center.dx * size.width,
      center.dy * size.height,
    );
    final radius = size.shortestSide * 0.17 * sizeFactor;
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addOval(Rect.fromCircle(center: spotlightCenter, radius: radius));
    canvas.drawPath(
      path,
      Paint()..color = Colors.black.withValues(alpha: 0.58),
    );
    canvas.drawCircle(
      spotlightCenter,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = color.withValues(alpha: 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawCircle(
      spotlightCenter,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color.withValues(alpha: 0.85),
    );
  }

  @override
  bool shouldRepaint(_SpotlightPainter oldDelegate) =>
      oldDelegate.center != center ||
      oldDelegate.sizeFactor != sizeFactor ||
      oldDelegate.color != color;
}

IconData _laserShapeIcon(LaserShape shape) => switch (shape) {
  LaserShape.dot => Icons.circle,
  LaserShape.arrow => Icons.near_me,
  LaserShape.mouse => Icons.mouse,
  LaserShape.hand => Icons.pan_tool_alt,
  LaserShape.crosshair => Icons.my_location,
  LaserShape.pin => Icons.place,
  LaserShape.spotlight => Icons.highlight,
};

class LaserShapeIcon extends StatelessWidget {
  const LaserShapeIcon({
    super.key,
    required this.shape,
    required this.size,
    this.color,
    this.shadows,
  });

  final LaserShape shape;
  final double size;
  final Color? color;
  final List<Shadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(
      _laserShapeIcon(shape),
      size: size,
      color: color,
      shadows: shadows,
    );
    return shape == LaserShape.arrow
        ? Transform.flip(flipX: true, child: icon)
        : icon;
  }
}

double _markerSize(LaserAppearance appearance) =>
    (appearance.shape == LaserShape.dot ? 16.0 : 28.0) * appearance.size.factor;

Offset _hotspot(LaserShape shape) => switch (shape) {
  // Align the pointed end of the Material glyph with the slide coordinate.
  LaserShape.arrow => const Offset(3 / 24, 3 / 24),
  LaserShape.hand => const Offset(11.5 / 24, 3 / 24),
  LaserShape.pin => const Offset(.5, 22 / 24),
  _ => const Offset(.5, .5),
};

class LaserMarker extends StatelessWidget {
  const LaserMarker({super.key, required this.appearance});

  final LaserAppearance appearance;

  @override
  Widget build(BuildContext context) {
    final size = _markerSize(appearance);
    final color = Color(appearance.color.argb);
    if (appearance.shape != LaserShape.dot) {
      return LaserShapeIcon(
        shape: appearance.shape,
        size: size,
        color: color,
        shadows: const [
          Shadow(color: Colors.white, blurRadius: 2),
          Shadow(color: Colors.black, blurRadius: 3),
          Shadow(color: Colors.black, offset: Offset(0, 1), blurRadius: 3),
        ],
      );
    }
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _LaserDot(color)),
    );
  }
}

class _LaserDot extends CustomPainter {
  const _LaserDot(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    canvas.drawCircle(
      center,
      size.shortestSide * 5 / 16,
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_LaserDot oldDelegate) => oldDelegate.color != color;
}

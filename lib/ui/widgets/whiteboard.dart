import 'package:flutter/material.dart';

import '../../domain/entities/slide_annotation.dart';

const whiteboardSize = Size(16, 9);

Rect whiteboardImageRect(
  Size boardSize,
  WhiteboardImagePlacement placement, {
  Size? imageSize,
}) {
  final maxSize = Size(
    boardSize.width * placement.scale,
    boardSize.height * placement.scale,
  );
  final fitted = imageSize != null && !imageSize.isEmpty
      ? applyBoxFit(BoxFit.contain, imageSize, maxSize).destination
      : maxSize;
  return Rect.fromCenter(
    center: Offset(
      boardSize.width * placement.x,
      boardSize.height * placement.y,
    ),
    width: fitted.width,
    height: fitted.height,
  );
}

class Whiteboard extends StatelessWidget {
  const Whiteboard({
    super.key,
    this.child,
    this.background = WhiteboardBackground.plain,
    this.backgroundImage,
    this.backgroundImagePlacement = const WhiteboardImagePlacement(),
  });
  final Widget? child;
  final WhiteboardBackground background;
  final Widget? backgroundImage;
  final WhiteboardImagePlacement backgroundImagePlacement;

  @override
  Widget build(BuildContext context) {
    final fillColor = WhiteboardBackgroundPainter.fillColor(background);
    final foreground = backgroundImage == null
        ? child
        : LayoutBuilder(
            builder: (context, bounds) => Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned.fromRect(
                  rect: whiteboardImageRect(
                    bounds.biggest,
                    backgroundImagePlacement,
                  ),
                  child: Center(child: backgroundImage!),
                ),
                ?child,
              ],
            ),
          );
    final content =
        background == WhiteboardBackground.grid ||
            background == WhiteboardBackground.dots ||
            background == WhiteboardBackground.lined
        ? CustomPaint(
            painter: WhiteboardBackgroundPainter(background),
            child: foreground,
          )
        : foreground;
    return Semantics(
      container: true,
      label: 'Quadro branco',
      image: true,
      child: AspectRatio(
        aspectRatio: whiteboardSize.aspectRatio,
        child: ColoredBox(color: fillColor, child: content),
      ),
    );
  }
}

class WhiteboardBackgroundPainter extends CustomPainter {
  const WhiteboardBackgroundPainter(this.background);

  final WhiteboardBackground background;
  static Color fillColor(WhiteboardBackground background) =>
      background == WhiteboardBackground.dark
      ? const Color(0xFF1A2421)
      : Colors.white;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty ||
        background == WhiteboardBackground.plain ||
        background == WhiteboardBackground.dark) {
      return;
    }
    final step = size.height / 18;
    if (step <= 0) return;
    if (background == WhiteboardBackground.dots) {
      final dotPaint = Paint()
        ..color = const Color(0xFFD0D7DE)
        ..style = PaintingStyle.fill;
      final radius = (size.height / 720).clamp(0.9, 1.8);
      for (var x = step; x < size.width; x += step) {
        for (var y = step; y < size.height; y += step) {
          canvas.drawCircle(Offset(x, y), radius, dotPaint);
        }
      }
      return;
    }
    final paint = Paint()
      ..color = background == WhiteboardBackground.grid
          ? const Color(0xFFE2E6EA)
          : const Color(0xFFD8E0EA)
      ..strokeWidth = (size.height / 720).clamp(0.8, 1.5);
    if (background == WhiteboardBackground.grid) {
      for (var x = step; x < size.width; x += step) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      }
    }
    for (var y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(WhiteboardBackgroundPainter oldDelegate) =>
      oldDelegate.background != background;
}

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../domain/entities/laser.dart';
import '../../widgets/laser_overlay.dart';

class PresenterLaserInput extends StatelessWidget {
  const PresenterLaserInput({
    super.key,
    required this.slideSize,
    required this.enabled,
    required this.position,
    required this.mouseButton,
    required this.onPoint,
    required this.onToggle,
  });

  final Size slideSize;
  final bool enabled;
  final ValueListenable<LaserMark?> position;
  final LaserMouseButton? mouseButton;
  final void Function(LaserPoint?, bool tracing) onPoint;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final slide = slideImageRect(slideSize, bounds.biggest);

      LaserPoint? locate(PointerEvent event) {
        final location = event.localPosition;
        if (slide.isEmpty || !slide.contains(location)) return null;
        return (
          x: (location.dx - slide.left) / slide.width,
          y: (location.dy - slide.top) / slide.height,
        );
      }

      void move(PointerEvent event) {
        if (event.kind != PointerDeviceKind.mouse) return;
        onPoint(locate(event), event.buttons & kPrimaryMouseButton != 0);
      }

      return ValueListenableBuilder<LaserMark?>(
        valueListenable: position,
        builder: (context, mark, child) => MouseRegion(
          cursor: enabled && mark != null && !slide.isEmpty
              ? SystemMouseCursors.none
              : MouseCursor.defer,
          onEnter: move,
          onHover: move,
          onExit: (_) => onPoint(null, false),
          child: child,
        ),
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerMove: move,
          onPointerCancel: (_) => onPoint(null, false),
          onPointerUp: move,
          onPointerDown: (event) {
            if (event.kind != PointerDeviceKind.mouse) return;
            final point = locate(event);
            if (point != null && event.buttons == mouseButton?.mask) {
              onPoint(point, false);
              onToggle();
            }
            onPoint(point, event.buttons & kPrimaryMouseButton != 0);
          },
          child: const SizedBox.expand(),
        ),
      );
    },
  );
}

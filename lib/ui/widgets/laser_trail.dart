import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../domain/entities/laser.dart';

const _lifetime = Duration(seconds: 1);

/// Reconstructs the short-lived trail from the same samples as the laser head.
class LaserTrail extends StatefulWidget {
  const LaserTrail({super.key, required this.position});

  final ValueListenable<LaserMark?> position;

  @override
  State<LaserTrail> createState() => _LaserTrailState();
}

class _LaserTrailState extends State<LaserTrail>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final List<_TrailSegment> _segments = [];
  Duration _elapsed = Duration.zero;
  LaserMark? _previous;

  LaserMark? _effectiveMark(LaserMark? mark) =>
      mark?.appearance.shape == LaserShape.spotlight ? null : mark;

  @override
  void initState() {
    super.initState();
    _previous = _effectiveMark(widget.position.value);
    widget.position.addListener(_sample);
  }

  @override
  void didUpdateWidget(LaserTrail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.position == widget.position) return;
    oldWidget.position.removeListener(_sample);
    widget.position.addListener(_sample);
    _reset();
    _previous = _effectiveMark(widget.position.value);
  }

  void _sample() {
    final mark = _effectiveMark(widget.position.value);
    final previous = _previous;
    _previous = mark;
    if (mark == null) {
      if (_segments.isNotEmpty) setState(_reset);
      return;
    }
    if (mark.stroke == null ||
        previous == null ||
        mark.stroke != previous.stroke ||
        (mark.x == previous.x && mark.y == previous.y)) {
      return;
    }
    if (!_ticker.isActive) _ticker.start();
    setState(() {
      _segments.add((
        from: Offset(previous.x, previous.y),
        to: Offset(mark.x, mark.y),
        appearance: mark.appearance,
        started: _elapsed,
      ));
    });
  }

  void _tick(Duration elapsed) {
    setState(() {
      _elapsed = elapsed;
      _segments.removeWhere((part) => _elapsed - part.started >= _lifetime);
      if (_segments.isEmpty) _reset();
    });
  }

  void _reset() {
    _ticker.stop();
    _segments.clear();
    _elapsed = Duration.zero;
  }

  @override
  void dispose() {
    widget.position.removeListener(_sample);
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _segments.isEmpty
      ? const SizedBox.expand()
      : CustomPaint(
          painter: _TrailPainter(List.of(_segments), _elapsed),
          size: Size.infinite,
        );
}

typedef _TrailSegment = ({
  Offset from,
  Offset to,
  LaserAppearance appearance,
  Duration started,
});

class _TrailPainter extends CustomPainter {
  const _TrailPainter(this.segments, this.elapsed);

  final List<_TrailSegment> segments;
  final Duration elapsed;

  @override
  void paint(Canvas canvas, Size size) {
    Offset scale(Offset point) =>
        Offset(point.dx * size.width, point.dy * size.height);

    // Composite the trail once so adjacent translucent segments do not
    // accumulate opacity at their rounded joins.
    canvas.saveLayer(Offset.zero & size, Paint());
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..blendMode = BlendMode.src;
    for (final segment in segments) {
      final remaining =
          1 -
          (elapsed - segment.started).inMicroseconds / _lifetime.inMicroseconds;
      final alpha = remaining * remaining;
      final width = 5 * segment.appearance.size.factor * remaining;
      final color = Color(segment.appearance.color.argb);
      final from = scale(segment.from);
      final to = scale(segment.to);
      paint
        ..color = color.withValues(alpha: alpha)
        ..strokeWidth = width;
      canvas.drawLine(from, to, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TrailPainter oldDelegate) =>
      elapsed != oldDelegate.elapsed ||
      !listEquals(segments, oldDelegate.segments);
}

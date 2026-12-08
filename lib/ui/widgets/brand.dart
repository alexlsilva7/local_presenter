import 'package:flutter/material.dart';

import '../../core/ui/app_theme.dart';

const appName = 'Apresentaqui';

class Brand extends StatelessWidget {
  const Brand({super.key, this.size = 26});

  final double size;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      BrandSymbol(size: size),
      SizedBox(width: size * .12),
      Flexible(
        child: Text(
          appName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: size * .74,
            fontWeight: FontWeight.w700,
            letterSpacing: -.35,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ),
    ],
  );
}

class BrandSymbol extends StatelessWidget {
  const BrandSymbol({super.key, this.size = 26});

  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _BrandSymbolPainter(Theme.of(context).colorScheme.primary),
  );
}

class _BrandSymbolPainter extends CustomPainter {
  _BrandSymbolPainter(this.color);

  final Color color;
  static final _frame = Path()
    ..moveTo(43, 11)
    ..arcToPoint(const Offset(51, 19), radius: const Radius.circular(8))
    ..lineTo(51, 20.5)
    ..lineTo(45.5, 20.5)
    ..lineTo(45.5, 19)
    ..arcToPoint(
      const Offset(43, 16.5),
      radius: const Radius.circular(2.5),
      clockwise: false,
    )
    ..lineTo(16, 16.5)
    ..arcToPoint(
      const Offset(13.5, 19),
      radius: const Radius.circular(2.5),
      clockwise: false,
    )
    ..lineTo(13.5, 33)
    ..arcToPoint(
      const Offset(16, 35.5),
      radius: const Radius.circular(2.5),
      clockwise: false,
    )
    ..lineTo(16.5, 35.5)
    ..lineTo(16.5, 41)
    ..lineTo(16, 41)
    ..arcToPoint(const Offset(8, 33), radius: const Radius.circular(8))
    ..lineTo(8, 19)
    ..arcToPoint(const Offset(16, 11), radius: const Radius.circular(8))
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    canvas.save();
    canvas.scale(size.width / 64, size.height / 64);
    canvas.drawPath(_frame, paint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(22, 26, 35, 25),
        const Radius.circular(6),
      ),
      paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BrandSymbolPainter oldDelegate) =>
      oldDelegate.color != color;
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(
    this.label, {
    super.key,
    this.warning = false,
    this.dark = false,
  });
  final String label;
  final bool warning;
  final bool dark;
  @override
  Widget build(BuildContext context) {
    final foreground = warning
        ? (dark ? AppColors.warningDark : AppColors.warning)
        : (dark ? AppColors.connectedDark : AppColors.connected);
    final background = warning
        ? (dark ? AppColors.warningDarkSurface : AppColors.warningSurface)
        : (dark
              ? AppPalette.of(context).darkSurface
              : AppColors.connectedSurface);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: foreground,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: foreground,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

class PollResultAnimation extends StatelessWidget {
  const PollResultAnimation({
    super.key,
    required this.fraction,
    required this.builder,
  });

  final double fraction;
  final ValueWidgetBuilder<double> builder;

  @override
  Widget build(BuildContext context) {
    final target = fraction.clamp(0.0, 1.0);
    if (MediaQuery.disableAnimationsOf(context)) {
      return builder(context, target, null);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: target),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      builder: builder,
    );
  }
}

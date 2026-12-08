import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';

class SlideStepIndicator extends StatelessWidget {
  const SlideStepIndicator({
    super.key,
    required this.stepCount,
    this.currentStep,
    this.compact = false,
  }) : assert(stepCount > 0),
       assert(compact || currentStep != null);

  final int stepCount;
  final int? currentStep;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final current = currentStep;
    final label = compact
        ? '$stepCount ${stepCount == 1 ? 'etapa' : 'etapas'}'
        : 'Etapa $current de $stepCount';
    final active = compact
        ? AppPalette.of(context).action
        : AppPalette.of(context).accent;
    final remaining = compact
        ? AppPalette.of(context).muted
        : AppPalette.of(context).darkText;
    return Semantics(
      container: !compact,
      liveRegion: !compact,
      excludeSemantics: true,
      label: label,
      child: LayoutBuilder(
        builder: (context, bounds) => Row(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, track) {
                  if (track.maxWidth < stepCount * 8) {
                    return LinearProgressIndicator(
                      value: (current ?? 0) / stepCount,
                      minHeight: 4,
                      color: active,
                      backgroundColor: remaining,
                      borderRadius: BorderRadius.circular(3),
                    );
                  }
                  return Row(
                    children: [
                      for (var step = 1; step <= stepCount; step++) ...[
                        if (step > 1) const SizedBox(width: 3),
                        Expanded(
                          child: Container(
                            height: step == current ? 6 : 4,
                            decoration: BoxDecoration(
                              color: current != null && step <= current
                                  ? active
                                  : null,
                              border: Border.all(
                                color: current != null && step <= current
                                    ? active
                                    : remaining,
                              ),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

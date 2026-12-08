import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../../../domain/entities/classroom_tools.dart';

/// Presenter-side queue for students who raised their hand (Levantar a mão).
class ClassroomHandsSection extends StatelessWidget {
  const ClassroomHandsSection({
    super.key,
    required this.hands,
    required this.enabled,
    this.compact = false,
    this.onSetEnabled,
    this.onToggleCalled,
    this.onLowerHand,
    this.onLowerAll,
  });

  final List<RaisedHand> hands;
  final bool enabled;
  final bool compact;
  final ValueChanged<bool>? onSetEnabled;
  final ValueChanged<String>? onToggleCalled;
  final ValueChanged<String>? onLowerHand;
  final VoidCallback? onLowerAll;

  String _waitingTime(int raisedAtMs) {
    final diffSec =
        (DateTime.now().millisecondsSinceEpoch - raisedAtMs) ~/ 1000;
    if (diffSec < 45) return 'agora';
    final minutes = diffSec ~/ 60;
    if (minutes < 60) return 'há ${minutes}min';
    final hours = minutes ~/ 60;
    return 'há ${hours}h';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final palette = AppPalette.of(context);
    final dark = theme.brightness == Brightness.dark;
    final highlightColor = dark ? AppColors.warningDark : AppColors.warning;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                enabled ? 'Fila liberada' : 'Fila pausada',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: enabled ? colors.onSurface : palette.muted,
                ),
              ),
            ),
            if (onSetEnabled != null)
              Transform.scale(
                scale: 0.85,
                alignment: Alignment.centerRight,
                child: Switch(value: enabled, onChanged: onSetEnabled),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (hands.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.pan_tool_outlined,
                  size: 28,
                  color: palette.muted.withValues(alpha: 0.7),
                ),
                const SizedBox(height: 6),
                Text(
                  'Nenhuma mão levantada no momento. Quando um aluno pedir a palavra, ele aparece aqui por ordem de chegada.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: palette.muted,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          )
        else ...[
          for (var i = 0; i < hands.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _RaisedHandCard(
              position: i + 1,
              hand: hands[i],
              waitingLabel: _waitingTime(hands[i].raisedAtMs),
              highlightColor: highlightColor,
              compact: compact,
              onToggleCalled: onToggleCalled == null
                  ? null
                  : () => onToggleCalled!(hands[i].id),
              onLower: onLowerHand == null
                  ? null
                  : () => onLowerHand!(hands[i].id),
            ),
          ],
          if (onLowerAll != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onLowerAll,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  visualDensity: VisualDensity.compact,
                  foregroundColor: AppColors.danger,
                ),
                icon: const Icon(Icons.clear_all_rounded, size: 17),
                label: const Text('Abaixar todas'),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _RaisedHandCard extends StatelessWidget {
  const _RaisedHandCard({
    required this.position,
    required this.hand,
    required this.waitingLabel,
    required this.highlightColor,
    required this.compact,
    this.onToggleCalled,
    this.onLower,
  });

  final int position;
  final RaisedHand hand;
  final String waitingLabel;
  final Color highlightColor;
  final bool compact;
  final VoidCallback? onToggleCalled;
  final VoidCallback? onLower;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final palette = AppPalette.of(context);

    return Container(
      padding: EdgeInsets.all(compact ? 10 : 12),
      decoration: BoxDecoration(
        color: hand.called
            ? highlightColor.withValues(alpha: 0.14)
            : theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: hand.called
              ? highlightColor
              : palette.border.withValues(alpha: 0.8),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: hand.called
                      ? highlightColor
                      : colors.primary.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$position',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: hand.called ? Colors.black : colors.primary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      hand.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontSize: compact ? 13 : 14,
                      ),
                    ),
                    Text(
                      hand.called ? 'Chamado agora' : waitingLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: hand.called ? highlightColor : palette.muted,
                        fontWeight: hand.called
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.pan_tool_rounded,
                size: 17,
                color: hand.called ? highlightColor : palette.muted,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (onToggleCalled != null)
                hand.called
                    ? FilledButton.tonalIcon(
                        onPressed: onToggleCalled,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 30),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          visualDensity: VisualDensity.compact,
                          textStyle: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        icon: const Icon(Icons.record_voice_over, size: 14),
                        label: const Text('Falando'),
                      )
                    : FilledButton.icon(
                        onPressed: onToggleCalled,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 30),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          visualDensity: VisualDensity.compact,
                          textStyle: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        icon: const Icon(
                          Icons.record_voice_over_outlined,
                          size: 14,
                        ),
                        label: const Text('Chamar'),
                      ),
              if (onLower != null)
                OutlinedButton.icon(
                  onPressed: onLower,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 30),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    visualDensity: VisualDensity.compact,
                    textStyle: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  icon: const Icon(Icons.check_rounded, size: 14),
                  label: const Text('Abaixar'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

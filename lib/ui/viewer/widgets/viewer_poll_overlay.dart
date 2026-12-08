import 'package:flutter/material.dart';

import '../../../domain/entities/classroom_tools.dart';
import '../../widgets/poll_result_animation.dart';

/// Floating student poll overlay with touch-friendly voting buttons,
/// post-vote confirmation, live result bars, and a minimize pill.
class ViewerPollOverlay extends StatefulWidget {
  const ViewerPollOverlay({
    super.key,
    required this.poll,
    required this.votedOptionIndex,
    required this.onVote,
  });

  final QuickPoll poll;
  final int? votedOptionIndex;
  final ValueChanged<int> onVote;

  @override
  State<ViewerPollOverlay> createState() => _ViewerPollOverlayState();
}

class _ViewerPollOverlayState extends State<ViewerPollOverlay> {
  bool _minimized = false;

  @override
  void didUpdateWidget(ViewerPollOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.poll.id != widget.poll.id) {
      _minimized = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final poll = widget.poll;
    if (_minimized) {
      return _buildMinimizedPill(context, poll);
    }
    return _buildExpandedCard(context, poll);
  }

  Widget _buildMinimizedPill(BuildContext context, QuickPoll poll) {
    final scheme = Theme.of(context).colorScheme;
    final needsVote = poll.isOpen && widget.votedOptionIndex == null;

    return Align(
      alignment: Alignment.bottomRight,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Material(
          color: needsVote ? scheme.primary : scheme.surfaceContainerHigh,
          elevation: 6,
          shadowColor: Colors.black.withValues(alpha: 0.3),
          shape: StadiumBorder(
            side: needsVote
                ? BorderSide.none
                : BorderSide(color: scheme.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => setState(() => _minimized = false),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.poll_outlined,
                    size: 18,
                    color: needsVote ? scheme.onPrimary : scheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Enquete',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: needsVote ? scheme.onPrimary : scheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExpandedCard(BuildContext context, QuickPoll poll) {
    final scheme = Theme.of(context).colorScheme;
    final votedIndex = widget.votedOptionIndex;
    final canVote = poll.isOpen && votedIndex == null;
    final showResults = poll.showResultsToStudents || !poll.isOpen;
    final question = poll.question.trim().isEmpty
        ? poll.preset.defaultQuestion
        : poll.question.trim();

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460, maxHeight: 360),
          child: Material(
            color: scheme.surfaceContainerHigh,
            elevation: 10,
            shadowColor: Colors.black.withValues(alpha: 0.35),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: scheme.primary.withValues(alpha: 0.45)),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 10, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Icon(
                          Icons.poll_outlined,
                          size: 20,
                          color: scheme.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            question,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              height: 1.3,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => setState(() => _minimized = true),
                        tooltip: 'Minimizar',
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: 36,
                        ),
                        icon: const Icon(Icons.keyboard_arrow_down_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: canVote
                        ? _buildVotingOptions(context, poll)
                        : _buildAfterVote(
                            context,
                            poll: poll,
                            votedIndex: votedIndex,
                            showResults: showResults,
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVotingOptions(
    BuildContext context,
    QuickPoll poll, {
    int? selectedIndex,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final allShort = poll.options.every((opt) => opt.length <= 6);

    if (allShort) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final columns = poll.options.length >= 4 ? 2 : poll.options.length;
          const spacing = 10.0;
          final itemWidth =
              (constraints.maxWidth - spacing * (columns - 1)) / columns;
          return Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [
              for (var i = 0; i < poll.options.length; i++)
                SizedBox(
                  width: itemWidth > 80 ? itemWidth : constraints.maxWidth,
                  child: FilledButton.tonal(
                    onPressed: i == selectedIndex
                        ? null
                        : () => widget.onVote(i),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      poll.options[i],
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < poll.options.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          FilledButton.tonal(
            onPressed: i == selectedIndex ? null : () => widget.onVote(i),
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 46),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              foregroundColor: scheme.onSurface,
            ),
            child: Text(
              poll.options[i],
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAfterVote(
    BuildContext context, {
    required QuickPoll poll,
    required int? votedIndex,
    required bool showResults,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final hasValidChoice =
        votedIndex != null &&
        votedIndex >= 0 &&
        votedIndex < poll.options.length;
    final chosenLabel = hasValidChoice ? poll.options[votedIndex] : null;
    final canChangeVote = poll.isOpen && poll.allowVoteChange;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: scheme.primaryContainer.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(
                hasValidChoice
                    ? Icons.check_circle_outline_rounded
                    : Icons.lock_outline_rounded,
                size: 18,
                color: scheme.onPrimaryContainer,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  hasValidChoice
                      ? 'Voto registrado: $chosenLabel'
                      : 'Enquete encerrada',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (canChangeVote) ...[
          const SizedBox(height: 8),
          Text(
            'Toque em outra opção para alterar seu voto',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
        if (showResults) ...[
          const SizedBox(height: 12),
          for (var i = 0; i < poll.options.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _PollResultBar(
              key: ValueKey((poll.id, i)),
              label: poll.options[i],
              count: poll.counts[i],
              fraction: poll.fractionFor(i),
              selected: i == votedIndex,
              onTap: canChangeVote && i != votedIndex
                  ? () => widget.onVote(i)
                  : null,
            ),
          ],
          const SizedBox(height: 8),
          Text(
            '${poll.totalVotes} ${poll.totalVotes == 1 ? 'voto' : 'votos'}',
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ] else ...[
          const SizedBox(height: 10),
          Text(
            'Voto registrado · Aguardando o professor liberar os resultados.',
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
          ),
          if (canChangeVote) ...[
            const SizedBox(height: 10),
            _buildVotingOptions(context, poll, selectedIndex: votedIndex),
          ],
        ],
      ],
    );
  }
}

class _PollResultBar extends StatelessWidget {
  const _PollResultBar({
    super.key,
    required this.label,
    required this.count,
    required this.fraction,
    required this.selected,
    this.onTap,
  });

  final String label;
  final int count;
  final double fraction;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final percent = (fraction * 100).round();

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? scheme.primary : scheme.onSurface,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$percent% ($count)',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: PollResultAnimation(
            fraction: fraction,
            builder: (context, value, _) => LinearProgressIndicator(
              value: value,
              semanticsValue: '$percent%',
              minHeight: 7,
              color: selected
                  ? scheme.primary
                  : scheme.primary.withValues(alpha: 0.45),
              backgroundColor: scheme.surfaceContainerHighest,
            ),
          ),
        ),
      ],
    );

    if (onTap == null) return content;

    return Semantics(
      button: true,
      label: 'Alterar voto para $label',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: content,
          ),
        ),
      ),
    );
  }
}

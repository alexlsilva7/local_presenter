import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../../../domain/entities/appearance_theme.dart';
import '../../../domain/entities/classroom_tools.dart';
import '../../widgets/poll_result_animation.dart';

class ProjectionPollOverlay extends StatelessWidget {
  const ProjectionPollOverlay({super.key, required this.poll, this.appearance});

  final QuickPoll poll;
  final AppearanceTheme? appearance;

  @override
  Widget build(BuildContext context) {
    final palette = appearance != null
        ? AppPalette.forTheme(appearance!)
        : AppPalette.of(context);
    final question = poll.question.trim().isNotEmpty
        ? poll.question.trim()
        : poll.preset.defaultQuestion;
    final statusLabel = poll.isOpen ? 'Votação aberta' : 'Votação encerrada';
    final totalVotes = poll.totalVotes;
    final votesLabel = '$totalVotes ${totalVotes == 1 ? 'voto' : 'votos'}';

    return Semantics(
      container: true,
      label: 'Enquete: $question. $statusLabel. $votesLabel.',
      child: SafeArea(
        minimum: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: SingleChildScrollView(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.dark.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: palette.darkBorder, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.55),
                      blurRadius: 32,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _PollStatusPill(
                            label: statusLabel,
                            isOpen: poll.isOpen,
                            palette: palette,
                          ),
                          Text(
                            votesLabel,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: palette.darkText,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Text(
                        question,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 24),
                      for (var i = 0; i < poll.options.length; i++) ...[
                        if (i > 0) const SizedBox(height: 16),
                        _PollOptionRow(
                          key: ValueKey((poll.id, i)),
                          label: poll.options[i],
                          count: i < poll.counts.length ? poll.counts[i] : 0,
                          fraction: poll.fractionFor(i),
                          palette: palette,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PollStatusPill extends StatelessWidget {
  const _PollStatusPill({
    required this.label,
    required this.isOpen,
    required this.palette,
  });

  final String label;
  final bool isOpen;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final background = isOpen
        ? AppColors.connected.withValues(alpha: 0.32)
        : palette.darkSurface;
    final foreground = isOpen ? AppColors.connectedDark : palette.darkText;
    final border = isOpen
        ? AppColors.connectedDark.withValues(alpha: 0.5)
        : palette.darkBorder;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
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
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }
}

class _PollOptionRow extends StatelessWidget {
  const _PollOptionRow({
    super.key,
    required this.label,
    required this.count,
    required this.fraction,
    required this.palette,
  });

  final String label;
  final int count;
  final double fraction;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final percent = (fraction * 100).round();
    final voteWord = count == 1 ? 'voto' : 'votos';

    return Semantics(
      container: true,
      label: '$label: $count $voteWord, $percent por cento',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '$count · $percent%',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: palette.accent,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              height: 16,
              color: palette.darkSurface,
              alignment: Alignment.centerLeft,
              child: PollResultAnimation(
                fraction: fraction,
                builder: (context, value, _) => FractionallySizedBox(
                  widthFactor: value,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: palette.accent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../../../domain/entities/classroom_tools.dart';

enum _QuestionFilter { pending, answered, all }

enum _QuestionSort { votes, recent }

/// Presenter-side Q&A management panel for student questions (Dúvidas).
class ClassroomQuestionsSection extends StatefulWidget {
  const ClassroomQuestionsSection({
    super.key,
    required this.questions,
    required this.enabled,
    this.compact = false,
    this.onSetEnabled,
    this.onToggleAnswered,
    this.onToggleProjected,
    this.onClearProjected,
    this.onRemove,
    this.onClearAnswered,
    this.onClearAll,
    this.onJumpToSlide,
  });

  final List<AudienceQuestion> questions;
  final bool enabled;
  final bool compact;
  final ValueChanged<bool>? onSetEnabled;
  final ValueChanged<String>? onToggleAnswered;
  final ValueChanged<String>? onToggleProjected;
  final VoidCallback? onClearProjected;
  final ValueChanged<String>? onRemove;
  final VoidCallback? onClearAnswered;
  final VoidCallback? onClearAll;
  final ValueChanged<int>? onJumpToSlide;

  @override
  State<ClassroomQuestionsSection> createState() =>
      _ClassroomQuestionsSectionState();
}

class _ClassroomQuestionsSectionState extends State<ClassroomQuestionsSection> {
  _QuestionFilter _filter = _QuestionFilter.pending;
  _QuestionSort _sort = _QuestionSort.votes;

  List<AudienceQuestion> _filteredQuestions() {
    final items = widget.questions.where((q) {
      return switch (_filter) {
        _QuestionFilter.pending => !q.answered,
        _QuestionFilter.answered => q.answered,
        _QuestionFilter.all => true,
      };
    }).toList();

    items.sort((a, b) {
      // Keep projected question at the top for quick visibility.
      if (a.projected != b.projected) return a.projected ? -1 : 1;
      if (_filter == _QuestionFilter.all && a.answered != b.answered) {
        return a.answered ? 1 : -1;
      }
      if (_sort == _QuestionSort.votes && a.upvotes != b.upvotes) {
        return b.upvotes.compareTo(a.upvotes);
      }
      return b.createdAtMs.compareTo(a.createdAtMs);
    });
    return items;
  }

  String _relativeTime(int createdAtMs) {
    final diffSec =
        (DateTime.now().millisecondsSinceEpoch - createdAtMs) ~/ 1000;
    if (diffSec < 45) return 'agora';
    final minutes = diffSec ~/ 60;
    if (minutes < 60) return '${minutes}min';
    final hours = minutes ~/ 60;
    return '${hours}h';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final palette = AppPalette.of(context);
    final pendingCount = widget.questions.where((q) => !q.answered).length;
    final answeredCount = widget.questions.length - pendingCount;
    final projected = widget.questions.where((q) => q.projected).firstOrNull;
    final visible = _filteredQuestions();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.enabled ? 'Recebendo dúvidas' : 'Dúvidas pausadas',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: widget.enabled ? colors.onSurface : palette.muted,
                ),
              ),
            ),
            if (widget.onSetEnabled != null)
              Transform.scale(
                scale: 0.85,
                alignment: Alignment.centerRight,
                child: Switch(
                  value: widget.enabled,
                  onChanged: widget.onSetEnabled,
                ),
              ),
          ],
        ),
        if (projected != null) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.primary.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                Icon(Icons.cast_connected, size: 16, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Dúvida projetada no telão',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.primary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: widget.onClearProjected,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 28),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('Ocultar'),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ChoiceChip(
              label: Text(
                'Pendentes ($pendingCount)',
                style: const TextStyle(fontSize: 11.5),
              ),
              selected: _filter == _QuestionFilter.pending,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onSelected: (_) =>
                  setState(() => _filter = _QuestionFilter.pending),
            ),
            ChoiceChip(
              label: Text(
                'Respondidas ($answeredCount)',
                style: const TextStyle(fontSize: 11.5),
              ),
              selected: _filter == _QuestionFilter.answered,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onSelected: (_) =>
                  setState(() => _filter = _QuestionFilter.answered),
            ),
            ChoiceChip(
              label: Text(
                'Todas (${widget.questions.length})',
                style: const TextStyle(fontSize: 11.5),
              ),
              selected: _filter == _QuestionFilter.all,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onSelected: (_) => setState(() => _filter = _QuestionFilter.all),
            ),
          ],
        ),
        if (widget.questions.length > 1) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                'Ordenar:',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: palette.muted,
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                onTap: () => setState(
                  () => _sort = _sort == _QuestionSort.votes
                      ? _QuestionSort.recent
                      : _QuestionSort.votes,
                ),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _sort == _QuestionSort.votes
                            ? Icons.thumb_up_alt_outlined
                            : Icons.schedule_rounded,
                        size: 13,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _sort == _QuestionSort.votes
                            ? 'Mais votadas'
                            : 'Mais recentes',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        if (visible.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.help_outline_rounded,
                  size: 28,
                  color: palette.muted.withValues(alpha: 0.7),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.questions.isEmpty
                      ? 'Nenhuma dúvida enviada ainda. Os alunos podem enviar perguntas pelo navegador.'
                      : _filter == _QuestionFilter.pending
                      ? 'Todas as dúvidas foram respondidas.'
                      : 'Nenhuma dúvida nesta categoria.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: palette.muted,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          )
        else
          for (var i = 0; i < visible.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _QuestionItemCard(
              question: visible[i],
              timeLabel: _relativeTime(visible[i].createdAtMs),
              compact: widget.compact,
              onToggleProjected: widget.onToggleProjected == null
                  ? null
                  : () => widget.onToggleProjected!(visible[i].id),
              onToggleAnswered: widget.onToggleAnswered == null
                  ? null
                  : () => widget.onToggleAnswered!(visible[i].id),
              onRemove: widget.onRemove == null
                  ? null
                  : () => widget.onRemove!(visible[i].id),
              onJumpToSlide:
                  widget.onJumpToSlide != null && visible[i].slideNumber != null
                  ? () => widget.onJumpToSlide!(visible[i].slideNumber! - 1)
                  : null,
            ),
          ],
        if (answeredCount > 0 || widget.questions.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            alignment: WrapAlignment.end,
            children: [
              if (answeredCount > 0 && widget.onClearAnswered != null)
                TextButton(
                  onPressed: widget.onClearAnswered,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('Limpar respondidas'),
                ),
              if (widget.questions.isNotEmpty && widget.onClearAll != null)
                TextButton(
                  onPressed: widget.onClearAll,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    visualDensity: VisualDensity.compact,
                    foregroundColor: AppColors.danger,
                  ),
                  child: const Text('Limpar tudo'),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _QuestionItemCard extends StatelessWidget {
  const _QuestionItemCard({
    required this.question,
    required this.timeLabel,
    required this.compact,
    this.onToggleProjected,
    this.onToggleAnswered,
    this.onRemove,
    this.onJumpToSlide,
  });

  final AudienceQuestion question;
  final String timeLabel;
  final bool compact;
  final VoidCallback? onToggleProjected;
  final VoidCallback? onToggleAnswered;
  final VoidCallback? onRemove;
  final VoidCallback? onJumpToSlide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final palette = AppPalette.of(context);
    final dark = theme.brightness == Brightness.dark;
    final answeredColor = dark ? AppColors.connectedDark : AppColors.connected;
    final author = question.isAnonymous ? 'Anônimo' : question.authorName.trim();

    return Container(
      padding: EdgeInsets.all(compact ? 10 : 12),
      decoration: BoxDecoration(
        color: question.projected
            ? colors.primary.withValues(alpha: 0.1)
            : theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: question.projected
              ? colors.primary
              : question.answered
              ? answeredColor.withValues(alpha: 0.4)
              : palette.border.withValues(alpha: 0.8),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      author,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: question.isAnonymous
                            ? palette.muted
                            : colors.onSurface,
                      ),
                    ),
                    Text(
                      '· $timeLabel',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: palette.muted,
                      ),
                    ),
                    if (question.slideNumber != null)
                      InkWell(
                        onTap: onJumpToSlide,
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: palette.border.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Slide ${question.slideNumber}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: onJumpToSlide != null
                                  ? colors.primary
                                  : palette.muted,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (question.upvotes > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.thumb_up_alt_rounded,
                        size: 11,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '+${question.upvotes}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: colors.primary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            question.text,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: compact ? 13 : 14,
              height: 1.38,
              color: question.answered ? palette.muted : colors.onSurface,
              decoration: question.answered
                  ? TextDecoration.lineThrough
                  : TextDecoration.none,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (!question.answered && onToggleProjected != null)
                question.projected
                    ? FilledButton.icon(
                        onPressed: onToggleProjected,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 30),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          visualDensity: VisualDensity.compact,
                          textStyle: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        icon: const Icon(Icons.cast_connected, size: 14),
                        label: const Text('No telão'),
                      )
                    : OutlinedButton.icon(
                        onPressed: onToggleProjected,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 30),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          visualDensity: VisualDensity.compact,
                          textStyle: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        icon: const Icon(Icons.cast, size: 14),
                        label: const Text('Projetar'),
                      ),
              if (onToggleAnswered != null)
                OutlinedButton.icon(
                  onPressed: onToggleAnswered,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 30),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    visualDensity: VisualDensity.compact,
                    foregroundColor: question.answered
                        ? answeredColor
                        : colors.onSurface,
                    side: BorderSide(
                      color: question.answered
                          ? answeredColor.withValues(alpha: 0.6)
                          : palette.border,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  icon: Icon(
                    question.answered
                        ? Icons.check_circle_rounded
                        : Icons.check_circle_outline_rounded,
                    size: 14,
                  ),
                  label: Text(question.answered ? 'Respondida' : 'Responder'),
                ),
              if (onRemove != null)
                IconButton(
                  tooltip: 'Remover dúvida',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 30,
                    minHeight: 30,
                  ),
                  onPressed: onRemove,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 16,
                    color: palette.muted,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

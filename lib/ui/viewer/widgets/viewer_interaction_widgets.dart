import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../../../domain/entities/classroom_tools.dart';
import '../viewer_view_model.dart';

/// Compact pill button for raising or lowering the student's hand.
class ViewerRaiseHandButton extends StatelessWidget {
  const ViewerRaiseHandButton({
    super.key,
    required this.raised,
    required this.called,
    required this.queuePosition,
    required this.onPressed,
    this.compact = false,
  });

  final bool raised;
  final bool called;
  final int queuePosition;
  final VoidCallback onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final warning = dark ? AppColors.warningDark : AppColors.warning;
    final bg = called
        ? warning
        : raised
        ? warning.withValues(alpha: 0.2)
        : scheme.surfaceContainerHigh.withValues(alpha: 0.94);
    final fg = called
        ? Colors.black
        : raised
        ? warning
        : scheme.onSurface;
    final label = called
        ? 'Chamado!'
        : raised
        ? (queuePosition > 0 ? '#$queuePosition' : 'Mão')
        : 'Mão';

    return Tooltip(
      message: called
          ? 'O professor chamou você — toque para abaixar a mão'
          : raised
          ? 'Mão levantada (posição #$queuePosition) — toque para abaixar'
          : 'Levantar a mão',
      child: Material(
        color: bg,
        elevation: compact ? 3 : 0,
        shape: StadiumBorder(
          side: BorderSide(
            color: called || raised ? warning : scheme.outlineVariant,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 10 : 12,
              vertical: compact ? 7 : 8,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  raised ? Icons.pan_tool_rounded : Icons.pan_tool_outlined,
                  size: 17,
                  color: fg,
                ),
                if (!compact || raised) ...[
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: fg,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact pill button that opens the class Q&A (Dúvidas) dialog.
class ViewerQuestionsButton extends StatelessWidget {
  const ViewerQuestionsButton({
    super.key,
    required this.pendingCount,
    required this.onPressed,
    this.compact = false,
  });

  final int pendingCount;
  final VoidCallback onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: pendingCount > 0
          ? 'Dúvidas da turma ($pendingCount)'
          : 'Enviar dúvida',
      child: Material(
        color: scheme.surfaceContainerHigh.withValues(alpha: 0.94),
        elevation: compact ? 3 : 0,
        shape: StadiumBorder(
          side: BorderSide(
            color: pendingCount > 0
                ? scheme.primary.withValues(alpha: 0.65)
                : scheme.outlineVariant,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 10 : 12,
              vertical: compact ? 7 : 8,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.help_outline_rounded,
                  size: 18,
                  color: pendingCount > 0 ? scheme.primary : scheme.onSurface,
                ),
                if (!compact) ...[
                  const SizedBox(width: 6),
                  Text(
                    'Dúvidas',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                ],
                if (pendingCount > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      pendingCount > 99 ? '99+' : '$pendingCount',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: scheme.onPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Floating card shown on the student's device when the teacher projects
/// a question for the whole class to read together.
class ViewerProjectedQuestionOverlay extends StatefulWidget {
  const ViewerProjectedQuestionOverlay({
    super.key,
    required this.question,
    this.alignTop = false,
  });

  final AudienceQuestion question;
  final bool alignTop;

  @override
  State<ViewerProjectedQuestionOverlay> createState() =>
      _ViewerProjectedQuestionOverlayState();
}

class _ViewerProjectedQuestionOverlayState
    extends State<ViewerProjectedQuestionOverlay> {
  bool _minimized = false;

  @override
  void didUpdateWidget(ViewerProjectedQuestionOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.question.id != widget.question.id) {
      _minimized = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final question = widget.question;
    final author = question.isAnonymous ? 'Anônimo' : question.authorName.trim();

    if (_minimized) {
      return Align(
        alignment: Alignment.bottomRight,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Material(
            color: scheme.primary,
            elevation: 6,
            shadowColor: Colors.black.withValues(alpha: 0.3),
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => setState(() => _minimized = false),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.help_outline_rounded,
                      size: 18,
                      color: scheme.onPrimary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Dúvida em destaque',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.onPrimary,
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

    return Align(
      alignment: widget.alignTop
          ? Alignment.topCenter
          : Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          12,
          widget.alignTop ? 54 : 8,
          12,
          12,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 340),
          child: Material(
            color: scheme.surfaceContainerHigh,
            elevation: 10,
            shadowColor: Colors.black.withValues(alpha: 0.35),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: scheme.primary.withValues(alpha: 0.6),
                width: 1.5,
              ),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 10, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.help_outline_rounded,
                        size: 20,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'Dúvida da turma',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: scheme.primary,
                              ),
                            ),
                            if (question.slideNumber != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  'Slide ${question.slideNumber}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            if (question.upvotes > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.primary.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '+${question.upvotes}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: scheme.primary,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                          ],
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
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Text(
                      question.text,
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        question.isAnonymous
                            ? Icons.person_outline_rounded
                            : Icons.person_rounded,
                        size: 15,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          author,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Prominent banner shown to a student when the teacher calls their raised hand.
class ViewerCalledHandBanner extends StatelessWidget {
  const ViewerCalledHandBanner({super.key, required this.onLowerHand});

  final VoidCallback onLowerHand;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final warning = dark ? AppColors.warningDark : AppColors.warning;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Material(
        color: warning,
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: 0.35),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.record_voice_over_rounded,
                size: 20,
                color: Colors.black,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'O professor chamou você!',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.black,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: onLowerHand,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.black,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('Abaixar mão'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact dialog prompting for an optional student name before raising a hand.
Future<void> showViewerRaiseHandDialog({
  required BuildContext context,
  required ViewerViewModel viewModel,
}) async {
  final controller = TextEditingController(text: viewModel.studentName);
  try {
    final submitted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.pan_tool_outlined, size: 22),
            SizedBox(width: 8),
            Text('Levantar a mão'),
          ],
        ),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Informe seu nome (opcional) para o professor saber quem chamar.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                maxLength: 40,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => Navigator.of(context).pop(true),
                decoration: const InputDecoration(
                  labelText: 'Seu nome (opcional)',
                  hintText: 'Ex.: Maria',
                  counterText: '',
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.pan_tool_rounded, size: 17),
            label: const Text('Levantar'),
          ),
        ],
      ),
    );
    if (submitted == true) {
      viewModel.raiseHand(name: controller.text);
    }
  } finally {
    controller.dispose();
  }
}

/// Student dialog for sending questions and upvoting (+1) classmates' questions.
class ViewerQuestionsDialog extends StatefulWidget {
  const ViewerQuestionsDialog({super.key, required this.viewModel});

  final ViewerViewModel viewModel;

  @override
  State<ViewerQuestionsDialog> createState() => _ViewerQuestionsDialogState();
}

class _ViewerQuestionsDialogState extends State<ViewerQuestionsDialog> {
  final _questionController = TextEditingController();
  late final TextEditingController _nameController = TextEditingController(
    text: widget.viewModel.studentName,
  );
  bool _anonymous = false;
  bool _justSent = false;
  Timer? _sentTimer;

  @override
  void dispose() {
    _sentTimer?.cancel();
    _questionController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  void _send() {
    final text = _questionController.text.trim();
    if (text.isEmpty || !widget.viewModel.questionsEnabled) return;
    widget.viewModel.submitQuestion(
      text: text,
      anonymous: _anonymous,
      authorName: _anonymous ? '' : _nameController.text,
    );
    _questionController.clear();
    _sentTimer?.cancel();
    setState(() => _justSent = true);
    _sentTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _justSent = false);
    });
  }

  List<AudienceQuestion> _sortedQuestions(List<AudienceQuestion> raw) {
    final list = List<AudienceQuestion>.from(raw);
    list.sort((a, b) {
      if (a.projected != b.projected) return a.projected ? -1 : 1;
      if (a.answered != b.answered) return a.answered ? 1 : -1;
      if (a.upvotes != b.upvotes) return b.upvotes.compareTo(a.upvotes);
      return b.createdAtMs.compareTo(a.createdAtMs);
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final answeredColor = dark ? AppColors.connectedDark : AppColors.connected;
    final displayed = vm.displayedSnapshot;
    final slideNumber =
        displayed != null && !displayed.isWhiteboard && !displayed.isBlack
        ? displayed.slideIndex + 1
        : null;
    final questions = _sortedQuestions(vm.questions);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 12, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.help_outline_rounded,
                    size: 22,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Dúvidas da turma',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Fechar',
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: vm.questionsEnabled
                    ? Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextField(
                              controller: _questionController,
                              maxLines: 3,
                              minLines: 2,
                              maxLength: 400,
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                hintText: slideNumber != null
                                    ? 'Escreva sua dúvida sobre o slide $slideNumber…'
                                    : 'Escreva sua dúvida para o professor…',
                                isDense: true,
                                counterText: '',
                                contentPadding: const EdgeInsets.all(10),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              alignment: WrapAlignment.spaceBetween,
                              children: [
                                if (!_anonymous)
                                  SizedBox(
                                    width: 170,
                                    child: TextField(
                                      controller: _nameController,
                                      maxLength: 40,
                                      onChanged: widget.viewModel.setStudentName,
                                      decoration: const InputDecoration(
                                        hintText: 'Seu nome (opcional)',
                                        isDense: true,
                                        counterText: '',
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 8,
                                        ),
                                      ),
                                    ),
                                  ),
                                InkWell(
                                  onTap: () =>
                                      setState(() => _anonymous = !_anonymous),
                                  borderRadius: BorderRadius.circular(8),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 2,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: Checkbox(
                                            value: _anonymous,
                                            onChanged: (value) => setState(
                                              () => _anonymous = value ?? false,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        const Text(
                                          'Anônimo',
                                          style: TextStyle(fontSize: 13),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                FilledButton.icon(
                                  onPressed:
                                      _questionController.text.trim().isEmpty ||
                                          !vm.connected
                                      ? null
                                      : _send,
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(0, 36),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                  ),
                                  icon: Icon(
                                    _justSent
                                        ? Icons.check_rounded
                                        : Icons.send_rounded,
                                    size: 16,
                                  ),
                                  label: Text(
                                    _justSent ? 'Enviada!' : 'Enviar',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      )
                    : Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        child: Text(
                          'O envio de novas dúvidas está pausado pelo professor.',
                          style: TextStyle(
                            fontSize: 13,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: questions.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.chat_bubble_outline_rounded,
                                size: 32,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Nenhuma dúvida enviada ainda.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: questions.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final q = questions[index];
                            final upvoted = vm.hasUpvotedQuestion(q.id);
                            final author = q.isAnonymous
                                ? 'Anônimo'
                                : q.authorName.trim();
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: q.projected
                                    ? scheme.primaryContainer.withValues(
                                        alpha: 0.35,
                                      )
                                    : scheme.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: q.projected
                                      ? scheme.primary
                                      : scheme.outlineVariant,
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              author,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: q.isAnonymous
                                                    ? scheme.onSurfaceVariant
                                                    : scheme.onSurface,
                                              ),
                                            ),
                                            if (q.slideNumber != null)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 1.5,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: scheme
                                                      .surfaceContainerHighest,
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  'Slide ${q.slideNumber}',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color:
                                                        scheme.onSurfaceVariant,
                                                  ),
                                                ),
                                              ),
                                            if (q.projected)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 1.5,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: scheme.primary,
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  'Em destaque',
                                                  style: TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: scheme.onPrimary,
                                                  ),
                                                ),
                                              ),
                                            if (q.answered)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 1.5,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: answeredColor
                                                      .withValues(alpha: 0.16),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  'Respondida',
                                                  style: TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: answeredColor,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          q.text,
                                          style: TextStyle(
                                            fontSize: 14,
                                            height: 1.38,
                                            color: q.answered
                                                ? scheme.onSurfaceVariant
                                                : scheme.onSurface,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (!q.answered) ...[
                                    const SizedBox(width: 10),
                                    Material(
                                      color: upvoted
                                          ? scheme.primary
                                          : scheme.surface,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                        side: BorderSide(
                                          color: upvoted
                                              ? scheme.primary
                                              : scheme.outlineVariant,
                                        ),
                                      ),
                                      clipBehavior: Clip.antiAlias,
                                      child: InkWell(
                                        onTap: vm.connected
                                            ? () =>
                                                  vm.toggleQuestionUpvote(q.id)
                                            : null,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 7,
                                          ),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                upvoted
                                                    ? Icons.thumb_up_alt_rounded
                                                    : Icons
                                                          .thumb_up_alt_outlined,
                                                size: 16,
                                                color: upvoted
                                                    ? scheme.onPrimary
                                                    : scheme.onSurface,
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                '+${q.upvotes}',
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: upvoted
                                                      ? scheme.onPrimary
                                                      : scheme.onSurface,
                                                  fontFeatures: const [
                                                    FontFeature.tabularFigures(),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

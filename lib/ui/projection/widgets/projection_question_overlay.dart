import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../../../domain/entities/appearance_theme.dart';
import '../../../domain/entities/classroom_tools.dart';

/// Full-visibility card projected on the big screen when the teacher highlights
/// a student question for the class to read together.
class ProjectionQuestionOverlay extends StatelessWidget {
  const ProjectionQuestionOverlay({
    super.key,
    required this.question,
    this.appearance,
  });

  final AudienceQuestion question;
  final AppearanceTheme? appearance;

  @override
  Widget build(BuildContext context) {
    final palette = appearance != null
        ? AppPalette.forTheme(appearance!)
        : AppPalette.of(context);
    final author = question.isAnonymous ? 'Anônimo' : question.authorName.trim();

    return Semantics(
      container: true,
      label:
          'Dúvida da turma: ${question.text}. Enviada por $author'
          '${question.slideNumber != null ? ' no slide ${question.slideNumber}' : ''}.',
      child: SafeArea(
        minimum: const EdgeInsets.all(28),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: SingleChildScrollView(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.dark.withValues(alpha: 0.95),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: palette.accent.withValues(alpha: 0.55),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.58),
                      blurRadius: 34,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: palette.accent.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: palette.accent.withValues(alpha: 0.5),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.help_outline_rounded,
                                  size: 16,
                                  color: palette.accent,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Dúvida da turma',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: palette.accent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (question.slideNumber != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: palette.darkSurface,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: palette.darkBorder),
                              ),
                              child: Text(
                                'Slide ${question.slideNumber}',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: palette.darkText,
                                ),
                              ),
                            ),
                          if (question.upvotes > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: palette.darkSurface,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: palette.darkBorder),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.thumb_up_alt_rounded,
                                    size: 14,
                                    color: palette.accent,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '+${question.upvotes}',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      Text(
                        question.text,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          height: 1.32,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Icon(
                            question.isAnonymous
                                ? Icons.person_outline_rounded
                                : Icons.person_rounded,
                            size: 18,
                            color: palette.darkText,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              author,
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                                color: palette.darkText,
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
        ),
      ),
    );
  }
}

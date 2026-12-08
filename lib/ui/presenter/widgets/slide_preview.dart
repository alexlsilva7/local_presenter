import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../../../domain/entities/presentation.dart';

class SlidePreview extends StatelessWidget {
  const SlidePreview({
    super.key,
    required this.slide,
    this.thumbnail = false,
    this.black = false,
    this.frame,
  });
  final Slide slide;
  final bool thumbnail;
  final bool black;
  final SlideFrame? frame;
  @override
  Widget build(BuildContext context) {
    final target =
        frame ?? (thumbnail ? slide.frames.last : slide.frames.first);
    final preparation = target.preparation;
    final image = Image.file(
      File(target.path),
      fit: BoxFit.contain,
      gaplessPlayback: !thumbnail,
      cacheWidth: thumbnail ? 480 : 1920,
      semanticLabel: slide.title,
      errorBuilder: (context, error, stack) =>
          const Center(child: Icon(Icons.broken_image_outlined)),
    );
    final radius = BorderRadius.circular(thumbnail ? 8 : 14);
    final preview = ClipRRect(
      borderRadius: radius,
      child: ColoredBox(
        color: black ? Colors.black : AppPalette.of(context).dark,
        child: AspectRatio(
          aspectRatio:
              (frame?.width ?? slide.width) / (frame?.height ?? slide.height),
          child: black
              ? const SizedBox.expand()
              : preparation == null
              ? image
              : ListenableBuilder(
                  key: ValueKey(target.path),
                  listenable: preparation,
                  builder: (context, _) {
                    if (preparation.result == true) return image;
                    if (preparation.result == false) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Falha ao preparar ${slide.title}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white),
                              ),
                              if (!thumbnail && preparation.canRetry) ...[
                                const SizedBox(height: 8),
                                TextButton.icon(
                                  onPressed: preparation.retry,
                                  style: TextButton.styleFrom(
                                    foregroundColor: Colors.white,
                                  ),
                                  icon: const Icon(Icons.refresh),
                                  label: const Text(
                                    'Tentar renderizar novamente',
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }
                    return Center(
                      child: CircularProgressIndicator(
                        semanticsLabel: 'Preparando ${slide.title}',
                      ),
                    );
                  },
                ),
        ),
      ),
    );
    if (!thumbnail) return preview;
    final palette = AppPalette.of(context);
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: palette.border),
      ),
      child: preview,
    );
  }
}

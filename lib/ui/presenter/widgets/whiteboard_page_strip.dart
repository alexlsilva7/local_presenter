import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../../../domain/entities/slide_annotation.dart';
import '../../widgets/slide_annotation_overlay.dart';
import '../../widgets/whiteboard.dart';
import '../presenter_view_model.dart';

/// Horizontal strip of live-rendered whiteboard page thumbnails shown beneath
/// the whiteboard whenever there are 2 or more pages.
class WhiteboardPageStrip extends StatefulWidget {
  const WhiteboardPageStrip({super.key, required this.viewModel});

  final PresenterViewModel viewModel;

  @override
  State<WhiteboardPageStrip> createState() => _WhiteboardPageStripState();
}

class _WhiteboardPageStripState extends State<WhiteboardPageStrip> {
  final _scrollController = ScrollController();
  int _lastPage = -1;
  int _lastCount = 0;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _ensureActiveVisible(int page, int count) {
    if (page == _lastPage && count == _lastCount) return;
    _lastPage = page;
    _lastCount = count;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      const itemExtent = 114.0;
      final target = (page * itemExtent - 60).clamp(
        0.0,
        _scrollController.position.maxScrollExtent,
      );
      _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final palette = AppPalette.of(context);
    final colors = Theme.of(context).colorScheme;

    return ListenableBuilder(
      listenable: Listenable.merge([vm, vm.annotationChanges]),
      builder: (context, _) {
        final snapshot = vm.snapshot;
        final count = snapshot.whiteboardPageCount;
        if (!snapshot.isWhiteboard || count <= 1) {
          return const SizedBox.shrink();
        }
        final active = snapshot.whiteboardPage;
        final background = snapshot.whiteboardBackground;
        _ensureActiveVisible(active, count);

        return Container(
          height: 78,
          decoration: BoxDecoration(
            color: palette.darkSurface,
            border: Border(
              top: BorderSide(
                color: palette.darkBorder.withValues(alpha: 0.7),
              ),
            ),
          ),
          child: ListView.separated(
            controller: _scrollController,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            itemCount: count + 1,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              if (index == count) {
                return _AddPageThumbnail(
                  enabled: vm.canAnnotate,
                  palette: palette,
                  colors: colors,
                  onTap: vm.addWhiteboardPage,
                );
              }
              final preview = vm.whiteboardPagePreview(index);
              final selected = index == active;
              return _WhiteboardPageThumb(
                key: ValueKey('wb_thumb_$index'),
                pageNumber: index + 1,
                selected: selected,
                background: background,
                imagePath: preview.image?.path,
                placement: preview.placement,
                marks: preview.marks,
                palette: palette,
                colors: colors,
                onTap: vm.canAnnotate
                    ? () => vm.selectWhiteboardPage(index)
                    : null,
              );
            },
          ),
        );
      },
    );
  }
}

class _WhiteboardPageThumb extends StatelessWidget {
  const _WhiteboardPageThumb({
    super.key,
    required this.pageNumber,
    required this.selected,
    required this.background,
    required this.imagePath,
    required this.placement,
    required this.marks,
    required this.palette,
    required this.colors,
    this.onTap,
  });

  final int pageNumber;
  final bool selected;
  final WhiteboardBackground background;
  final String? imagePath;
  final WhiteboardImagePlacement placement;
  final List<SlideAnnotation> marks;
  final AppPalette palette;
  final ColorScheme colors;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = selected ? colors.primary : palette.darkBorder;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Página $pageNumber do quadro branco',
      child: Tooltip(
        message: 'Página $pageNumber',
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 106,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: borderColor,
                  width: selected ? 2.2 : 1,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: colors.primary.withValues(alpha: 0.28),
                          blurRadius: 8,
                        ),
                      ]
                    : null,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6.5),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    IgnorePointer(
                      child: FittedBox(
                        fit: BoxFit.cover,
                        child: SizedBox(
                          width: 320,
                          height: 180,
                          child: Whiteboard(
                            background: background,
                            backgroundImage: imagePath == null
                                ? null
                                : Image.file(
                                    File(imagePath!),
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, _, _) =>
                                        const SizedBox.shrink(),
                                  ),
                            backgroundImagePlacement: placement,
                            child: marks.isEmpty
                                ? null
                                : SlideAnnotationOverlay(
                                    slideSize: whiteboardSize,
                                    marks: marks,
                                  ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 5,
                      bottom: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? colors.primary
                              : Colors.black.withValues(alpha: 0.68),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '$pageNumber',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: selected ? colors.onPrimary : Colors.white,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AddPageThumbnail extends StatelessWidget {
  const _AddPageThumbnail({
    required this.enabled,
    required this.palette,
    required this.colors,
    required this.onTap,
  });

  final bool enabled;
  final AppPalette palette;
  final ColorScheme colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Nova página do quadro',
      child: Material(
        color: palette.dark.withValues(alpha: 0.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: palette.darkBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: SizedBox(
            width: 72,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.add_rounded,
                  size: 20,
                  color: enabled ? colors.primary : palette.muted,
                ),
                const SizedBox(height: 2),
                Text(
                  'Nova',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: enabled ? palette.darkText : palette.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

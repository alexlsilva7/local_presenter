import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../../../domain/entities/slide_annotation.dart';
import '../presenter_view_model.dart';

class AnnotationToolbar extends StatelessWidget {
  const AnnotationToolbar({
    super.key,
    required this.viewModel,
    this.showColorPicker = true,
  });

  final PresenterViewModel viewModel;
  final bool showColorPicker;

  static const _tools = {
    AnnotationTool.cursor: (Icons.near_me_outlined, 'Cursor'),
    AnnotationTool.rectangle: (Icons.crop_square, 'Retângulo'),
    AnnotationTool.ellipse: (Icons.circle_outlined, 'Elipse'),
    AnnotationTool.arrow: (Icons.north_east, 'Seta'),
    AnnotationTool.line: (Icons.horizontal_rule, 'Linha'),
    AnnotationTool.pen: (Icons.edit_outlined, 'Caneta'),
    AnnotationTool.highlighter: (Icons.border_color_outlined, 'Marca-texto'),
    AnnotationTool.text: (Icons.title, 'Texto'),
    AnnotationTool.eraser: (Icons.backspace_outlined, 'Borracha'),
  };

  @override
  Widget build(BuildContext context) {
    final actionButtonStyle = IconButton.styleFrom(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    );
    final selectedActionStyle = actionButtonStyle.copyWith(
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? AppPalette.of(context).selection
            : null,
      ),
      side: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.focused)) {
          return BorderSide(color: AppPalette.of(context).ink, width: 2);
        }
        if (states.contains(WidgetState.selected)) {
          return BorderSide(color: AppPalette.of(context).action, width: 2);
        }
        return null;
      }),
    );
    return ListenableBuilder(
      listenable: Listenable.merge([viewModel, viewModel.annotationChanges]),
      builder: (context, _) {
        final showStepPersistenceToggle =
            !viewModel.snapshot.isWhiteboard &&
            (viewModel.snapshot.currentSlide?.frames.length ?? 1) > 1;
        final clearTooltip = viewModel.snapshot.isWhiteboard
            ? 'Limpar anotações deste quadro'
            : viewModel.keepAnnotationsAcrossSteps
            ? 'Limpar anotações deste slide'
            : 'Limpar anotações desta etapa';
        final page = viewModel.snapshot.whiteboardPage;
        final showTextSize =
            viewModel.annotationTool == AnnotationTool.text ||
            viewModel.selectedAnnotation?.tool == AnnotationTool.text;
        final pageCount = viewModel.snapshot.whiteboardPageCount;
        final bg = viewModel.snapshot.whiteboardBackground;
        final bgLabel = bg == WhiteboardBackground.dark
            ? 'Lousa escura'
            : bg.label;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 2,
              children: [
                for (final MapEntry(key: tool, value: (icon, label))
                    in _tools.entries)
                  IconButton(
                    tooltip: '$label · ${tool.key.toUpperCase()}',
                    isSelected:
                        viewModel.canAnnotate &&
                        viewModel.annotationTool == tool &&
                        !viewModel.laserEnabled &&
                        !viewModel.spotlightEnabled,
                    style:
                        IconButton.styleFrom(
                          iconSize: 36,
                          padding: const EdgeInsets.all(4),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ).copyWith(
                          backgroundColor: WidgetStateProperty.resolveWith(
                            (states) => states.contains(WidgetState.selected)
                                ? AppPalette.of(context).selection
                                : null,
                          ),
                          side: WidgetStateProperty.resolveWith((states) {
                            if (states.contains(WidgetState.focused)) {
                              return BorderSide(
                                color: AppPalette.of(context).ink,
                                width: 2,
                              );
                            }
                            if (states.contains(WidgetState.selected)) {
                              return BorderSide(
                                color: AppPalette.of(context).action,
                                width: 2,
                              );
                            }
                            return null;
                          }),
                        ),
                    icon: _ToolIcon(icon, tool.key),
                    onPressed: viewModel.canAnnotate
                        ? () => viewModel.selectAnnotationTool(tool)
                        : null,
                  ),
                if (showColorPicker)
                  PopupMenuButton<AnnotationColor>(
                    tooltip:
                        'Cor da anotação · ${viewModel.annotationColor.label}',
                    enabled: viewModel.canAnnotate,
                    initialValue: viewModel.annotationColor,
                    onSelected: viewModel.setAnnotationColor,
                    borderRadius: BorderRadius.circular(20),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Theme.of(context).dividerColor,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _ColorSwatch(viewModel.annotationColor),
                            const SizedBox(width: 2),
                            const Icon(Icons.arrow_drop_down, size: 18),
                          ],
                        ),
                      ),
                    ),
                    itemBuilder: (_) => [
                      for (final color in AnnotationColor.values)
                        CheckedPopupMenuItem(
                          value: color,
                          checked: viewModel.annotationColor == color,
                          child: Row(
                            children: [
                              _ColorSwatch(color),
                              const SizedBox(width: 10),
                              Text(color.label),
                            ],
                          ),
                        ),
                    ],
                  ),
                if (showTextSize)
                  _AnnotationTextSizePicker(viewModel: viewModel)
                else
                  PopupMenuButton<AnnotationStrokeWidth>(
                    tooltip:
                        'Espessura do traço · ${viewModel.annotationStrokeWidth.label}',
                    enabled: viewModel.canAnnotate,
                    initialValue: viewModel.annotationStrokeWidth,
                    onSelected: viewModel.setAnnotationStrokeWidth,
                    borderRadius: BorderRadius.circular(20),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Theme.of(context).dividerColor,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _StrokeWidthPreview(
                              viewModel.annotationStrokeWidth,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              viewModel.annotationStrokeWidth.label,
                              style: const TextStyle(fontSize: 12),
                            ),
                            const SizedBox(width: 2),
                            const Icon(Icons.arrow_drop_down, size: 18),
                          ],
                        ),
                      ),
                    ),
                    itemBuilder: (_) => [
                      for (final width in AnnotationStrokeWidth.values)
                        CheckedPopupMenuItem(
                          value: width,
                          checked: viewModel.annotationStrokeWidth == width,
                          child: Row(
                            children: [
                              _StrokeWidthPreview(width),
                              const SizedBox(width: 10),
                              Text(width.label),
                            ],
                          ),
                        ),
                    ],
                  ),
                IconButton(
                  tooltip: 'Desfazer · Ctrl+Z',
                  style: actionButtonStyle,
                  icon: const Icon(Icons.undo),
                  onPressed: viewModel.canUndoAnnotation
                      ? viewModel.undoAnnotation
                      : null,
                ),
                IconButton(
                  tooltip: 'Refazer · Ctrl+Shift+Z',
                  style: actionButtonStyle,
                  icon: const Icon(Icons.redo),
                  onPressed: viewModel.canRedoAnnotation
                      ? viewModel.redoAnnotation
                      : null,
                ),
                if (showStepPersistenceToggle)
                  IconButton(
                    tooltip: 'Manter anotações nas etapas do slide',
                    isSelected: viewModel.keepAnnotationsAcrossSteps,
                    style: selectedActionStyle,
                    icon: const Icon(Icons.layers_outlined),
                    onPressed: viewModel.canAnnotate
                        ? () => viewModel.setKeepAnnotationsAcrossSteps(
                            !viewModel.keepAnnotationsAcrossSteps,
                          )
                        : null,
                  ),
                IconButton(
                  tooltip: clearTooltip,
                  style: actionButtonStyle,
                  icon: const Icon(Icons.delete_sweep_outlined),
                  onPressed: viewModel.hasAnnotations
                      ? viewModel.clearAnnotations
                      : null,
                ),
              ],
            ),
            if (viewModel.snapshot.isWhiteboard) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Divider(
                  height: 1,
                  color: Theme.of(context).dividerColor.withValues(alpha: 0.65),
                ),
              ),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 4,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Theme.of(context).dividerColor,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Página anterior do quadro',
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                          padding: EdgeInsets.zero,
                          onPressed: viewModel.canAnnotate && page > 0
                              ? viewModel.previousWhiteboardPage
                              : null,
                          icon: const Icon(Icons.chevron_left, size: 17),
                        ),
                        PopupMenuButton<int>(
                          tooltip: 'Ir para uma página do quadro',
                          enabled: viewModel.canAnnotate && pageCount > 1,
                          initialValue: page,
                          onSelected: viewModel.selectWhiteboardPage,
                          itemBuilder: (_) => [
                            for (var index = 0; index < pageCount; index++)
                              CheckedPopupMenuItem(
                                value: index,
                                checked: index == page,
                                child: Text('Página ${index + 1}'),
                              ),
                          ],
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 3,
                            ),
                            child: Text(
                              'Página ${page + 1}/$pageCount',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Próxima página do quadro',
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                          padding: EdgeInsets.zero,
                          onPressed:
                              viewModel.canAnnotate && page + 1 < pageCount
                              ? viewModel.nextWhiteboardPage
                              : null,
                          icon: const Icon(Icons.chevron_right, size: 17),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: viewModel.canAnnotate
                        ? viewModel.addWhiteboardPage
                        : null,
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      minimumSize: const Size(0, 28),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                    ),
                    icon: const Icon(Icons.note_add_outlined, size: 14),
                    label: const Text('+ Página'),
                  ),
                  PopupMenuButton<WhiteboardBackground>(
                    tooltip: 'Fundo do quadro · $bgLabel',
                    enabled: viewModel.canAnnotate,
                    initialValue: bg,
                    onSelected: viewModel.setWhiteboardBackground,
                    borderRadius: BorderRadius.circular(8),
                    itemBuilder: (_) => [
                      for (final option in WhiteboardBackground.values)
                        CheckedPopupMenuItem(
                          value: option,
                          checked: bg == option,
                          child: Row(
                            children: [
                              _WhiteboardBackgroundSwatch(option),
                              const SizedBox(width: 10),
                              Text(
                                option == WhiteboardBackground.dark
                                    ? 'Lousa escura'
                                    : option.label,
                              ),
                            ],
                          ),
                        ),
                    ],
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Theme.of(context).dividerColor,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _WhiteboardBackgroundSwatch(bg),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                bgLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            const Icon(Icons.arrow_drop_down, size: 15),
                          ],
                        ),
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: viewModel.canAnnotate
                        ? viewModel.pasteClipboardImage
                        : null,
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      minimumSize: const Size(0, 28),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                    ),
                    icon: const Icon(Icons.content_paste_rounded, size: 14),
                    label: const Text('Colar imagem (Ctrl+V)'),
                  ),
                  if (viewModel.snapshot.whiteboardImage != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Theme.of(context).dividerColor,
                        ),
                      ),
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 2,
                        children: [
                          if (viewModel.annotationTool != AnnotationTool.cursor)
                            TextButton.icon(
                              onPressed: viewModel.canAnnotate
                                  ? () => viewModel.selectAnnotationTool(
                                      AnnotationTool.cursor,
                                    )
                                  : null,
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                minimumSize: const Size(0, 26),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                              ),
                              icon: const Icon(
                                Icons.open_with_rounded,
                                size: 13,
                              ),
                              label: const Text(
                                'Mover (V)',
                                style: TextStyle(fontSize: 11.5),
                              ),
                            ),
                          IconButton(
                            tooltip:
                                'Reduzir imagem · Use o cursor (V) para arrastar a imagem',
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(
                              minWidth: 26,
                              minHeight: 26,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed:
                                viewModel.canAnnotate &&
                                    viewModel.whiteboardImagePlacement.scale >
                                        0.15
                                ? () => viewModel.zoomWhiteboardImage(-0.1)
                                : null,
                            icon: const Icon(Icons.zoom_out, size: 16),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: Text(
                              '${(viewModel.whiteboardImagePlacement.scale * 100).round()}%',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip:
                                'Ampliar imagem · Use o cursor (V) para arrastar a imagem',
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(
                              minWidth: 26,
                              minHeight: 26,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed:
                                viewModel.canAnnotate &&
                                    viewModel.whiteboardImagePlacement.scale <
                                        1.0
                                ? () => viewModel.zoomWhiteboardImage(0.1)
                                : null,
                            icon: const Icon(Icons.zoom_in, size: 16),
                          ),
                          IconButton(
                            tooltip:
                                'Centralizar imagem · Use o cursor (V) para arrastar a imagem',
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(
                              minWidth: 26,
                              minHeight: 26,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: viewModel.canAnnotate
                                ? viewModel.resetWhiteboardImagePlacement
                                : null,
                            icon: const Icon(
                              Icons.center_focus_strong_outlined,
                              size: 15,
                            ),
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: viewModel.canAnnotate
                          ? viewModel.clearWhiteboardImage
                          : null,
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        minimumSize: const Size(0, 28),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        foregroundColor: AppColors.danger,
                      ),
                      icon: const Icon(Icons.hide_image_outlined, size: 14),
                      label: const Text('Remover imagem'),
                    ),
                  ],
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

class _AnnotationTextSizePicker extends StatelessWidget {
  const _AnnotationTextSizePicker({required this.viewModel});

  final PresenterViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final size = viewModel.annotationTextSize;
    return PopupMenuButton<AnnotationTextSize>(
      tooltip: 'Tamanho do texto · ${size.label}',
      enabled:
          viewModel.canAnnotate &&
          !viewModel.laserEnabled &&
          !viewModel.spotlightEnabled,
      initialValue: size,
      onSelected: viewModel.setAnnotationTextSize,
      borderRadius: BorderRadius.circular(20),
      itemBuilder: (_) => [
        for (final option in AnnotationTextSize.values)
          CheckedPopupMenuItem(
            value: option,
            checked: size == option,
            child: Text(option.label),
          ),
      ],
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Theme.of(context).dividerColor),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.format_size, size: 18),
              const SizedBox(width: 4),
              Text(size.label, style: const TextStyle(fontSize: 12)),
              const Icon(Icons.arrow_drop_down, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolIcon extends StatelessWidget {
  const _ToolIcon(this.icon, this.keyLabel);

  final IconData icon;
  final String keyLabel;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 19),
          if (MediaQuery.textScalerOf(context).scale(10) <= 14)
            Text(
              keyLabel.toUpperCase(),
              style: const TextStyle(fontSize: 10, height: 1.1),
            ),
        ],
      ),
    ),
  );
}

class _ColorSwatch extends StatelessWidget {
  const _ColorSwatch(this.color);

  final AnnotationColor color;

  @override
  Widget build(BuildContext context) {
    final fill = Color(color.argb);
    final outline = fill.computeLuminance() > .65
        ? AppPalette.of(context).ink
        : Theme.of(context).colorScheme.outline;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: Border.all(color: outline),
      ),
      child: const SizedBox.square(dimension: 20),
    );
  }
}

class _StrokeWidthPreview extends StatelessWidget {
  const _StrokeWidthPreview(this.width);

  final AnnotationStrokeWidth width;

  @override
  Widget build(BuildContext context) {
    final height = switch (width) {
      AnnotationStrokeWidth.thin => 2.0,
      AnnotationStrokeWidth.medium => 3.5,
      AnnotationStrokeWidth.thick => 6.0,
    };
    return SizedBox(
      width: 18,
      height: 18,
      child: Center(
        child: Container(
          width: 16,
          height: height,
          decoration: BoxDecoration(
            color: AppPalette.of(context).ink,
            borderRadius: BorderRadius.circular(height / 2),
          ),
        ),
      ),
    );
  }
}

class AnnotationColorRail extends StatelessWidget {
  const AnnotationColorRail({super.key, required this.viewModel});

  final PresenterViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([viewModel, viewModel.annotationChanges]),
      builder: (context, _) {
        final enabled = viewModel.canAnnotate;
        final activeColor = viewModel.annotationColor;
        return Material(
          color: theme.colorScheme.surface.withValues(alpha: 0.94),
          elevation: 4,
          shadowColor: Colors.black.withValues(alpha: 0.25),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: theme.dividerColor),
          ),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < AnnotationColor.values.length; i++) ...[
                  if (i > 0) const SizedBox(height: 6),
                  _ColorRailButton(
                    color: AnnotationColor.values[i],
                    selected: activeColor == AnnotationColor.values[i],
                    enabled: enabled,
                    actionColor: palette.action,
                    onTap: () =>
                        viewModel.setAnnotationColor(AnnotationColor.values[i]),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ColorRailButton extends StatelessWidget {
  const _ColorRailButton({
    required this.color,
    required this.selected,
    required this.enabled,
    required this.actionColor,
    required this.onTap,
  });

  final AnnotationColor color;
  final bool selected;
  final bool enabled;
  final Color actionColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    label: 'Cor ${color.label}',
    child: Tooltip(
      message: 'Cor · ${color.label}',
      child: InkResponse(
        onTap: enabled ? onTap : null,
        radius: 18,
        child: Container(
          width: 30,
          height: 30,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? actionColor : Colors.transparent,
              width: 2,
            ),
          ),
          child: Center(
            child: Opacity(
              opacity: enabled ? 1.0 : 0.45,
              child: _ColorSwatch(color),
            ),
          ),
        ),
      ),
    ),
  );
}

class _WhiteboardBackgroundSwatch extends StatelessWidget {
  const _WhiteboardBackgroundSwatch(this.background);

  final WhiteboardBackground background;

  @override
  Widget build(BuildContext context) {
    final isDark = background == WhiteboardBackground.dark;
    final fill = isDark ? const Color(0xFF1A2421) : Colors.white;
    final lineColor = isDark
        ? Colors.white.withValues(alpha: 0.16)
        : const Color(0xFFB8C4D0);
    return Container(
      width: 22,
      height: 15,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: Theme.of(context).dividerColor,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: _MiniBgPainter(background, lineColor),
      ),
    );
  }
}

class _MiniBgPainter extends CustomPainter {
  const _MiniBgPainter(this.background, this.color);

  final WhiteboardBackground background;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (background == WhiteboardBackground.plain ||
        background == WhiteboardBackground.dark) {
      return;
    }
    final paint = Paint()
      ..color = color
      ..strokeWidth = 0.8;
    if (background == WhiteboardBackground.dots) {
      for (var x = 4.5; x < size.width - 2; x += 5) {
        for (var y = 4.0; y < size.height - 2; y += 4.5) {
          canvas.drawCircle(Offset(x, y), 0.75, paint..style = PaintingStyle.fill);
        }
      }
      return;
    }
    if (background == WhiteboardBackground.grid) {
      for (var x = 5.5; x < size.width - 2; x += 5.5) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      }
    }
    for (var y = 4.5; y < size.height - 2; y += 4.5) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_MiniBgPainter oldDelegate) =>
      oldDelegate.background != background || oldDelegate.color != color;
}

import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../../core/ui/app_theme.dart';
import '../../../domain/entities/presentation.dart';
import '../../../domain/entities/recent_presentation.dart';
import '../../widgets/brand.dart';
import 'slide_preview.dart';

class ImportPanel extends StatefulWidget {
  const ImportPanel({
    super.key,
    required this.recents,
    required this.busy,
    required this.progress,
    required this.ended,
    required this.onChoose,
    required this.onDemo,
    required this.onPaths,
    required this.onCancel,
    required this.onOpenRecent,
    required this.onRemoveRecent,
    this.onClearRecents,
    this.serverRunning = false,
    this.onStopSharing,
    this.onOpenWhiteboard,
  });

  final List<RecentPresentation> recents;
  final bool busy, ended;
  final bool serverRunning;
  final ImportProgress progress;
  final VoidCallback onChoose, onDemo, onCancel;
  final VoidCallback? onClearRecents;
  final VoidCallback? onStopSharing;
  final VoidCallback? onOpenWhiteboard;
  final ValueChanged<List<String>> onPaths;
  final ValueChanged<RecentPresentation> onOpenRecent, onRemoveRecent;

  @override
  State<ImportPanel> createState() => _ImportPanelState();
}

class _ImportPanelState extends State<ImportPanel> {
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    return DropTarget(
      onDragEntered: (_) => setState(() => _dragging = !widget.busy),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: (details) {
        setState(() => _dragging = false);
        if (!widget.busy) {
          widget.onPaths(details.files.map((file) => file.path).toList());
        }
      },
      child: LayoutBuilder(
        builder: (context, bounds) => SingleChildScrollView(
          padding: EdgeInsets.all(bounds.maxWidth < 640 ? 16 : 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: _PreparationHome(
                ended: widget.ended,
                serverRunning: widget.serverRunning,
                onStopSharing: widget.onStopSharing,
                body: widget.busy
                    ? _ImportProgressPanel(
                        progress: widget.progress,
                        onCancel: widget.onCancel,
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _ImportOptions(
                            dragging: _dragging,
                            onChoose: widget.onChoose,
                            onDemo: widget.onDemo,
                            onOpenWhiteboard: widget.onOpenWhiteboard,
                            hasRecents: widget.recents.isNotEmpty,
                          ),
                          const SizedBox(height: 24),
                          _RecentFiles(
                            entries: widget.recents,
                            onOpen: widget.onOpenRecent,
                            onRemove: widget.onRemoveRecent,
                            onClear: widget.onClearRecents,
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

class ReorderPanel extends StatelessWidget {
  const ReorderPanel({
    super.key,
    required this.deck,
    required this.onBack,
    required this.onReorder,
    this.onToggleHidden,
    this.onInsertBlank,
    this.onRemoveSlide,
  });

  final Presentation deck;
  final VoidCallback onBack;
  final void Function(int, int) onReorder;
  final ValueChanged<int>? onToggleHidden;
  final ValueChanged<int>? onInsertBlank;
  final ValueChanged<int>? onRemoveSlide;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final gutter = bounds.maxWidth < 640 ? 16.0 : 32.0;
      final header = Padding(
        padding: EdgeInsets.fromLTRB(gutter, 20, gutter, 16),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 12,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Tooltip(
                  message: deck.title,
                  child: Semantics(
                    header: true,
                    child: Text(
                      deck.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${deck.slides.length} ${deck.slides.length == 1 ? 'slide' : 'slides'}${deck.isStaticPptx ? ' · PPTX estático' : ''}',
                  style: TextStyle(color: AppPalette.of(context).muted),
                ),
              ],
            ),
          ],
        ),
      );
      final footer = Container(
        padding: EdgeInsets.symmetric(horizontal: gutter, vertical: 12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border(top: BorderSide(color: AppPalette.of(context).border)),
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 8,
          spacing: 16,
          children: [
            Text(
              'Arraste ou use as setas para reordenar, oculte slides ou insira um slide em branco.',
              style: TextStyle(color: AppPalette.of(context).muted),
            ),
            FilledButton.icon(
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back),
              label: const Text('Voltar à apresentação'),
            ),
          ],
        ),
      );
      final columns = (bounds.maxWidth / 285).floor().clamp(1, 5);
      final grid = SliverGrid.builder(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisExtent: MediaQuery.textScalerOf(context).scale(14) + 212,
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
        ),
        itemCount: deck.slides.length,
        itemBuilder: (context, index) {
          final slide = deck.slides[index];
          return DragTarget<int>(
            onWillAcceptWithDetails: (details) => details.data != index,
            onAcceptWithDetails: (details) => onReorder(details.data, index),
            builder: (context, candidateData, _) {
              final dropTarget = candidateData.isNotEmpty;
              final card = _ImportSlideCard(
                slide: slide,
                number: index + 1,
                highlighted: dropTarget,
                onEarlier: index == 0
                    ? null
                    : () => onReorder(index, index - 1),
                onLater: index == deck.slides.length - 1
                    ? null
                    : () => onReorder(index, index + 1),
                onToggleHidden: onToggleHidden == null
                    ? null
                    : () => onToggleHidden!(index),
                onInsertBlank: onInsertBlank == null
                    ? null
                    : () => onInsertBlank!(index),
                onRemoveSlide:
                    onRemoveSlide != null &&
                        slide.removable &&
                        deck.slides.length > 1
                    ? () => onRemoveSlide!(index)
                    : null,
              );
              return Draggable<int>(
                data: index,
                feedback: Material(
                  elevation: 6,
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: 240,
                    height: 180,
                    child: Opacity(opacity: 0.9, child: card),
                  ),
                ),
                childWhenDragging: Opacity(opacity: 0.35, child: card),
                child: card,
              );
            },
          );
        },
      );
      final scrollFooter =
          bounds.maxHeight < 360 ||
          MediaQuery.textScalerOf(context).scale(16) > 23;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: header),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 20),
                  sliver: grid,
                ),
                if (scrollFooter) SliverToBoxAdapter(child: footer),
              ],
            ),
          ),
          if (!scrollFooter) footer,
        ],
      );
    },
  );
}

enum _RecentFileType { pptx, pdf, image, other }

_RecentFileType _getFileType(RecentPresentation entry) {
  if (entry.paths.length > 1) {
    return _RecentFileType.image;
  }
  if (entry.paths.isEmpty) {
    return _RecentFileType.other;
  }
  final ext = p.extension(entry.paths.first).toLowerCase();
  if (ext == '.pptx' || ext == '.ppt') {
    return _RecentFileType.pptx;
  }
  if (ext == '.pdf') {
    return _RecentFileType.pdf;
  }
  if (ext == '.png' ||
      ext == '.jpg' ||
      ext == '.jpeg' ||
      ext == '.webp' ||
      ext == '.gif' ||
      ext == '.bmp') {
    return _RecentFileType.image;
  }
  return _RecentFileType.other;
}

String _formatFriendlyPath(String fullPath) {
  final dir = p.dirname(fullPath);
  if (dir.isEmpty || dir == '.') return fullPath;
  final parent = p.basename(dir);
  if (parent.isEmpty || parent == '.' || parent == '/' || parent == '\\') {
    return dir;
  }
  final grandDir = p.dirname(dir);
  final grandParent = p.basename(grandDir);
  if (grandParent.isNotEmpty &&
      grandParent != '.' &&
      grandParent != '/' &&
      grandParent != '\\') {
    return '…${p.separator}$grandParent${p.separator}$parent';
  }
  return parent;
}

class _FileTypeBadge extends StatelessWidget {
  const _FileTypeBadge({required this.entry});

  final RecentPresentation entry;

  @override
  Widget build(BuildContext context) {
    final type = _getFileType(entry);
    final (Color bg, Color fg, IconData icon, String tag) = switch (type) {
      _RecentFileType.pptx => (
        const Color(0xFFFFEFE6),
        const Color(0xFFD84315),
        Icons.slideshow_outlined,
        'PPTX',
      ),
      _RecentFileType.pdf => (
        const Color(0xFFFFEBEE),
        const Color(0xFFC62828),
        Icons.picture_as_pdf_outlined,
        'PDF',
      ),
      _RecentFileType.image => (
        const Color(0xFFE8F1FD),
        const Color(0xFF1565C0),
        Icons.image_outlined,
        'IMG',
      ),
      _RecentFileType.other => (
        const Color(0xFFF1F3F5),
        const Color(0xFF495057),
        Icons.description_outlined,
        'DOC',
      ),
    };

    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 20, color: fg),
          const SizedBox(height: 2),
          Text(
            tag,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              color: fg,
              letterSpacing: 0.5,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentFileTile extends StatelessWidget {
  const _RecentFileTile({
    required this.entry,
    required this.onOpen,
    required this.onRemove,
  });

  final RecentPresentation entry;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final hasMultiple = entry.paths.length > 1;
    final firstPath = entry.paths.isNotEmpty ? entry.paths.first : '';
    final titleText = hasMultiple
        ? '${entry.paths.length} imagens · ${p.basename(firstPath)}'
        : (firstPath.isNotEmpty ? p.basename(firstPath) : entry.title);
    final fullTooltip = entry.paths.length <= 1
        ? firstPath
        : entry.paths.join('\n');
    final friendlyPath = firstPath.isNotEmpty
        ? _formatFriendlyPath(firstPath)
        : '';

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: _FileTypeBadge(entry: entry),
      title: Text(
        titleText,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
      subtitle: Tooltip(
        message: fullTooltip,
        child: Text(
          friendlyPath,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: palette.muted, fontSize: 12),
        ),
      ),
      onTap: onOpen,
      trailing: IconButton(
        tooltip: 'Remover ${entry.title} dos recentes',
        icon: const Icon(Icons.close, size: 18),
        onPressed: onRemove,
      ),
    );
  }
}

class _RecentFiles extends StatelessWidget {
  const _RecentFiles({
    required this.entries,
    required this.onOpen,
    required this.onRemove,
    this.onClear,
  });

  final List<RecentPresentation> entries;
  final ValueChanged<RecentPresentation> onOpen, onRemove;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Arquivos recentes',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            if (entries.isNotEmpty && onClear != null)
              TextButton.icon(
                onPressed: onClear,
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: const Text('Limpar lista'),
                style: TextButton.styleFrom(
                  foregroundColor: palette.muted,
                  visualDensity: VisualDensity.compact,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (entries.isEmpty)
          Text(
            'Os arquivos que você abrir aparecerão aqui.',
            style: TextStyle(color: palette.muted),
          ),
        if (entries.isNotEmpty)
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: palette.border),
            ),
            child: Column(
              children: [
                for (var i = 0; i < entries.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: palette.border.withValues(alpha: 0.5),
                    ),
                  _RecentFileTile(
                    entry: entries[i],
                    onOpen: () => onOpen(entries[i]),
                    onRemove: () => onRemove(entries[i]),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _NeutralBadge extends StatelessWidget {
  const _NeutralBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: palette.canvas,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: palette.muted,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              color: palette.ink,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _PreparationHome extends StatelessWidget {
  const _PreparationHome({
    required this.ended,
    required this.serverRunning,
    this.onStopSharing,
    required this.body,
  });

  final bool ended;
  final bool serverRunning;
  final VoidCallback? onStopSharing;
  final Widget body;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (ended) ...[
        const Align(
          alignment: Alignment.centerLeft,
          child: _NeutralBadge(label: 'Apresentação encerrada'),
        ),
        const SizedBox(height: 12),
        if (serverRunning) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.warningSurface.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.warning.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.sensors_outlined,
                  size: 20,
                  color: AppColors.warning,
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'O site continua exibindo a mensagem de encerramento para a turma.',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppColors.warning,
                    ),
                  ),
                ),
                if (onStopSharing != null) ...[
                  const SizedBox(width: 12),
                  OutlinedButton(
                    onPressed: onStopSharing,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.warning,
                      side: const BorderSide(color: AppColors.warning),
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text('Parar compartilhamento'),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
      ],
      Semantics(
        header: true,
        child: Text(
          'Sua apresentação',
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'Abra um arquivo ou inicie um quadro branco para começar.',
        style: TextStyle(fontSize: 16, color: AppPalette.of(context).muted),
      ),
      const SizedBox(height: 24),
      body,
    ],
  );
}

class _ImportOptions extends StatelessWidget {
  const _ImportOptions({
    required this.dragging,
    required this.onChoose,
    required this.onDemo,
    required this.hasRecents,
    this.onOpenWhiteboard,
  });

  final bool dragging;
  final VoidCallback onChoose, onDemo;
  final VoidCallback? onOpenWhiteboard;
  final bool hasRecents;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final isCompact = hasRecents;

    final upload = Material(
      color: dragging
          ? palette.selection
          : Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: dragging ? palette.action : palette.border,
          width: 2,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onChoose,
        hoverColor: palette.selection.withValues(alpha: 0.35),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 20,
            vertical: isCompact ? 24 : 44,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.selection,
                  borderRadius: BorderRadius.all(
                    Radius.circular(isCompact ? 14 : 18),
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.all(isCompact ? 12 : 18),
                  child: Icon(
                    Icons.folder_open_outlined,
                    size: isCompact ? 26 : 32,
                    color: palette.action,
                  ),
                ),
              ),
              SizedBox(height: isCompact ? 12 : 20),
              Text(
                dragging ? 'Solte para abrir' : 'Arraste seus arquivos aqui',
                textAlign: TextAlign.center,
                style:
                    (isCompact
                            ? Theme.of(context).textTheme.titleMedium
                            : Theme.of(context).textTheme.titleLarge)
                        ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                'PowerPoint (.pptx), PDF, PNG ou JPG',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.muted,
                  fontSize: isCompact ? 13 : 14,
                ),
              ),
              SizedBox(height: isCompact ? 16 : 24),
              if (isCompact)
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: onChoose,
                      icon: const Icon(Icons.folder_open, size: 18),
                      label: const Text('Abrir arquivo'),
                    ),
                    if (onOpenWhiteboard != null)
                      OutlinedButton.icon(
                        onPressed: onOpenWhiteboard,
                        icon: const Icon(Icons.co_present_outlined, size: 18),
                        label: const Text('Abrir quadro branco'),
                      ),
                    OutlinedButton.icon(
                      onPressed: onDemo,
                      icon: const Icon(Icons.slideshow_outlined, size: 18),
                      label: const Text('Carregar exemplo'),
                    ),
                  ],
                )
              else
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: onChoose,
                      icon: const Icon(Icons.folder_open),
                      label: const Text('Abrir arquivo'),
                    ),
                    if (onOpenWhiteboard != null)
                      OutlinedButton.icon(
                        onPressed: onOpenWhiteboard,
                        icon: const Icon(Icons.co_present_outlined),
                        label: const Text('Abrir quadro branco'),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );

    if (hasRecents) {
      return upload;
    }

    final demo = Theme(
      data: appTheme(dark: true, appearance: palette.appearance),
      child: Material(
        color: palette.dark,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BrandSymbol(size: 36),
              const SizedBox(height: 16),
              const Text(
                'Experimente com um exemplo',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 21,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Carregue slides de exemplo e veja como o QR Code abre a apresentação em outro aparelho na mesma rede.',
                style: TextStyle(color: palette.darkText, height: 1.5),
              ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: onDemo,
                icon: const Icon(Icons.slideshow_outlined),
                label: const Text('Carregar exemplo'),
              ),
            ],
          ),
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, bounds) {
        final wide = bounds.maxWidth >= 720;
        return wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 2, child: upload),
                  const SizedBox(width: 20),
                  Expanded(child: demo),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [upload, const SizedBox(height: 16), demo],
              );
      },
    );
  }
}

class _ImportSlideCard extends StatelessWidget {
  const _ImportSlideCard({
    required this.slide,
    required this.number,
    required this.onEarlier,
    required this.onLater,
    this.highlighted = false,
    this.onToggleHidden,
    this.onInsertBlank,
    this.onRemoveSlide,
  });

  final Slide slide;
  final int number;
  final bool highlighted;
  final VoidCallback? onEarlier,
      onLater,
      onToggleHidden,
      onInsertBlank,
      onRemoveSlide;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: highlighted ? palette.action : palette.border,
          width: highlighted ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ColoredBox(
              color: palette.canvas,
              child: InkWell(
                onTap: () {
                  slide.preparation?.prioritize();
                  showDialog<void>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: Text(slide.title),
                      content: SizedBox(
                        width: MediaQuery.sizeOf(context).width * .7,
                        child: SlidePreview(slide: slide),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Fechar'),
                        ),
                      ],
                    ),
                  );
                },
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Opacity(
                      opacity: slide.hidden ? 0.45 : 1.0,
                      child: Center(
                        child: SlidePreview(slide: slide, thumbnail: true),
                      ),
                    ),
                    if (slide.hidden)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.visibility_off_outlined,
                                size: 12,
                                color: Colors.white,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Oculto',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Tooltip(
                  message: slide.title,
                  child: Text(
                    '$number  ${slide.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              if (onToggleHidden != null)
                IconButton(
                  tooltip: slide.hidden ? 'Mostrar slide' : 'Ocultar slide',
                  constraints: const BoxConstraints.tightFor(
                    width: 32,
                    height: 32,
                  ),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  onPressed: onToggleHidden,
                  icon: Icon(
                    slide.hidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 18,
                  ),
                ),
              if (onInsertBlank != null)
                IconButton(
                  tooltip: 'Inserir slide em branco após este',
                  constraints: const BoxConstraints.tightFor(
                    width: 32,
                    height: 32,
                  ),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  onPressed: onInsertBlank,
                  icon: const Icon(Icons.add_box_outlined, size: 18),
                ),
              if (onRemoveSlide != null)
                IconButton(
                  tooltip: 'Remover slide temporário',
                  constraints: const BoxConstraints.tightFor(
                    width: 32,
                    height: 32,
                  ),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  onPressed: onRemoveSlide,
                  icon: const Icon(Icons.delete_outline, size: 18),
                ),
              IconButton(
                tooltip: 'Mover slide $number para antes',
                constraints: const BoxConstraints.tightFor(
                  width: 32,
                  height: 32,
                ),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                onPressed: onEarlier,
                icon: const Icon(Icons.arrow_back, size: 18),
              ),
              IconButton(
                tooltip: 'Mover slide $number para depois',
                constraints: const BoxConstraints.tightFor(
                  width: 32,
                  height: 32,
                ),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                onPressed: onLater,
                icon: const Icon(Icons.arrow_forward, size: 18),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ImportProgressPanel extends StatefulWidget {
  const _ImportProgressPanel({required this.progress, required this.onCancel});

  final ImportProgress progress;
  final VoidCallback onCancel;

  @override
  State<_ImportProgressPanel> createState() => _ImportProgressPanelState();
}

class _ImportProgressPanelState extends State<_ImportProgressPanel> {
  Timer? _timer;
  DateTime? _startedAt;
  Duration _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(_ImportProgressPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.progress.showElapsed != widget.progress.showElapsed) {
      _syncTimer();
    }
  }

  void _syncTimer() {
    if (widget.progress.showElapsed) {
      _startedAt ??= DateTime.now();
      _elapsed = DateTime.now().difference(_startedAt!);
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _startedAt == null) return;
        setState(() => _elapsed = DateTime.now().difference(_startedAt!));
      });
    } else {
      _timer?.cancel();
      _timer = null;
      _startedAt = null;
      _elapsed = Duration.zero;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = widget.progress;
    final detail = progress.detail;
    final minutes = (_elapsed.inSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_elapsed.inSeconds % 60).toString().padLeft(2, '0');
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 560),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border.all(color: AppPalette.of(context).border),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${progress.stage}…',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (detail != null && detail.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                detail,
                style: TextStyle(color: AppPalette.of(context).muted),
              ),
            ],
            const SizedBox(height: 16),
            LinearProgressIndicator(
              value: progress.fraction,
              semanticsLabel: 'Progresso da abertura',
            ),
            if (progress.total != 0 || progress.showElapsed) ...[
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                runSpacing: 4,
                children: [
                  if (progress.total != 0)
                    Text('${progress.completed} de ${progress.total} imagens'),
                  if (progress.showElapsed)
                    Text(
                      'Tempo decorrido: $minutes:$seconds',
                      style: TextStyle(
                        color: AppPalette.of(context).muted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: widget.onCancel,
                child: const Text('Cancelar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

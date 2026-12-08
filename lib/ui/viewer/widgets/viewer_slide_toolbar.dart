import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';

class ViewerSlideToolbar extends StatelessWidget {
  const ViewerSlideToolbar({
    super.key,
    required this.positionLabel,
    required this.slideNumber,
    required this.slideCount,
    required this.fullscreen,
    required this.vertical,
    required this.onFullscreen,
    required this.connected,
    this.step,
    this.whiteboard = false,
    this.whiteboardPage = 0,
    this.whiteboardPageCount = 1,
    this.presenterPosition,
    this.onChooseSlide,
    this.onPrevious,
    this.onNext,
    this.onFollowLive,
    this.onZoomIn,
    this.onZoomOut,
    this.onZoomReset,
    this.isFavorite = false,
    this.onToggleFavorite,
    this.notesOpen = false,
    this.hasNote = false,
    this.onToggleNotes,
    this.onDownloadSlide,
  });

  final String positionLabel;
  final int slideNumber, slideCount;
  final String? step, presenterPosition;
  final bool whiteboard;
  final int whiteboardPage, whiteboardPageCount;
  final bool fullscreen, vertical, connected;
  final VoidCallback onFullscreen;
  final VoidCallback? onChooseSlide, onPrevious, onNext, onFollowLive;
  final VoidCallback? onZoomIn, onZoomOut, onZoomReset;
  final bool isFavorite, notesOpen, hasNote;
  final VoidCallback? onToggleFavorite, onToggleNotes, onDownloadSlide;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final whiteboardLabel = whiteboardPageCount > 1
        ? 'Quadro ${whiteboardPage + 1}/$whiteboardPageCount'
        : 'Quadro';
    final whiteboardSemantics = whiteboardPageCount > 1
        ? 'Quadro branco ${whiteboardPage + 1} de $whiteboardPageCount'
        : 'Quadro branco';
    final positionText = Text(
      whiteboard ? whiteboardLabel : '$slideNumber/$slideCount',
      semanticsLabel: whiteboard ? whiteboardSemantics : positionLabel,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
    );
    final position = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        positionText,
        if (step != null)
          ExcludeSemantics(
            child: Text(
              step!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: palette.darkText,
              ),
            ),
          ),
      ],
    );
    final counter = Semantics(
      liveRegion: true,
      hint: onChooseSlide != null ? 'Abrir seletor de slides' : null,
      child: onChooseSlide != null
          ? TextButton(
              onPressed: onChooseSlide,
              style: TextButton.styleFrom(padding: const EdgeInsets.all(4)),
              child: position,
            )
          : Padding(padding: const EdgeInsets.all(4), child: position),
    );
    final fullscreenButton = IconButton(
      onPressed: onFullscreen,
      tooltip: fullscreen
          ? 'Sair da tela cheia'
          : 'Ver em tela cheia (F)',
      icon: Icon(fullscreen ? Icons.fullscreen_exit : Icons.fullscreen),
    );
    final showZoom = onZoomIn != null || onZoomOut != null;
    final zoomButton = PopupMenuButton<VoidCallback>(
      tooltip: 'Zoom do slide (+/−/0)',
      icon: const Icon(Icons.zoom_in),
      onSelected: (action) => action(),
      itemBuilder: (context) => [
        PopupMenuItem(
          value: onZoomIn,
          enabled: onZoomIn != null,
          child: const Text('Ampliar'),
        ),
        PopupMenuItem(
          value: onZoomOut,
          enabled: onZoomOut != null,
          child: const Text('Reduzir'),
        ),
        PopupMenuItem(
          value: onZoomReset,
          enabled: onZoomReset != null,
          child: const Text('Ajustar à tela'),
        ),
      ],
    );
    final canNavigate = onChooseSlide != null;
    final previous = IconButton(
      onPressed: onPrevious,
      tooltip: 'Anterior (←)',
      icon: const Icon(Icons.chevron_left),
    );
    final next = IconButton(
      onPressed: onNext,
      tooltip: 'Próximo (→)',
      icon: const Icon(Icons.chevron_right),
    );
    final live = connected && presenterPosition == null
        ? null
        : _LiveIndicator(
            connected: connected,
            presenterPosition: presenterPosition,
            onFollowLive: onFollowLive,
          );
    final favoriteButton = IconButton(
      onPressed: onToggleFavorite,
      tooltip: isFavorite
          ? 'Remover dos favoritos'
          : 'Marcar para revisar depois',
      icon: Icon(
        isFavorite ? Icons.star : Icons.star_border,
        color: isFavorite ? const Color(0xFFF59E0B) : null,
      ),
    );
    final notesButton = IconButton(
      onPressed: onToggleNotes,
      tooltip: 'Minhas anotações neste slide',
      isSelected: notesOpen,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(
            Icons.edit_note,
            color: notesOpen ? scheme.primary : null,
          ),
          if (hasNote && !notesOpen)
            Positioned(
              right: -1,
              top: -1,
              child: ExcludeSemantics(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    shape: BoxShape.circle,
                  ),
                  child: const SizedBox(width: 7, height: 7),
                ),
              ),
            ),
        ],
      ),
    );
    final downloadButton = onDownloadSlide == null
        ? null
        : IconButton(
            onPressed: onDownloadSlide,
            tooltip: 'Salvar slide com anotações (PNG)',
            icon: const Icon(Icons.download_outlined),
          );
    if (vertical) {
      final width = MediaQuery.textScalerOf(context)
          .scale(80)
          .clamp(80.0, 120.0);
      return SizedBox(
        width: width.toDouble(),
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  primary: false,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 8,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      counter,
                      if (canNavigate) ...[previous, next],
                      ?live,
                      if (onToggleFavorite != null ||
                          onToggleNotes != null ||
                          downloadButton != null)
                        Wrap(
                          alignment: WrapAlignment.center,
                          children: [
                            if (onToggleFavorite != null) favoriteButton,
                            if (onToggleNotes != null) notesButton,
                            ?downloadButton,
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (showZoom) zoomButton,
            fullscreenButton,
          ],
        ),
      );
    }
    final toolbarContent = Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        if (canNavigate) previous,
        counter,
        if (canNavigate) next,
        ?live,
        if (showZoom) zoomButton,
        fullscreenButton,
        if (onToggleFavorite != null) favoriteButton,
        if (onToggleNotes != null) notesButton,
        ?downloadButton,
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: isDark ? palette.darkSurface : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? palette.darkBorder : palette.border,
            width: .5,
          ),
          boxShadow: isDark
              ? null
              : const [
                  BoxShadow(
                    color: Color(0x08000000),
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: toolbarContent,
        ),
      ),
    );
  }
}

class _LiveIndicator extends StatelessWidget {
  const _LiveIndicator({
    required this.connected,
    required this.presenterPosition,
    this.onFollowLive,
  });

  final bool connected;
  final String? presenterPosition;
  final VoidCallback? onFollowLive;
  static const _liveRed = Color(0xFFFF536A);

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final reviewing = connected && onFollowLive != null;
    final following = connected && !reviewing;
    final status = !connected
        ? 'Sem conexão'
        : reviewing
        ? 'Em revisão'
        : 'Ao vivo';
    final badge = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: palette.darkSurface,
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        border: following
            ? Border.all(color: _liveRed.withValues(alpha: .4), width: 1.5)
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _PulsingDot(
              color: following ? _liveRed : palette.darkText,
              animate: following,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                status,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Tooltip(
      message: presenterPosition ?? status,
      excludeFromSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(liveRegion: true, hint: presenterPosition, child: badge),
          if (reviewing)
            TextButton.icon(
              onPressed: onFollowLive,
              icon: const Icon(Icons.play_arrow, size: 16),
              label: const Text('Voltar ao vivo', textAlign: TextAlign.center),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                textStyle: const TextStyle(fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

class _PulsingDot extends StatefulWidget {
  const _PulsingDot({required this.color, required this.animate});

  final Color color;
  final bool animate;

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _opacity = Tween(begin: 1.0, end: .3).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
    if (widget.animate) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(_PulsingDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.animate && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _opacity,
    builder: (context, _) => Opacity(
      opacity: widget.animate ? _opacity.value : 1.0,
      child: Icon(Icons.circle, size: 8, color: widget.color),
    ),
  );
}

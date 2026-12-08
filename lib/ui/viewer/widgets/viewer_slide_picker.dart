import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../viewer_view_model.dart';

class ViewerSlidePicker extends StatefulWidget {
  const ViewerSlidePicker({super.key, required this.viewModel});

  final ViewerViewModel viewModel;

  @override
  State<ViewerSlidePicker> createState() => _ViewerSlidePickerState();
}

class _ViewerSlidePickerState extends State<ViewerSlidePicker> {
  String _query = '';
  bool _favoritesOnly = false;

  @override
  void initState() {
    super.initState();
    widget.viewModel.addListener(_changed);
  }

  void _changed() {
    if (!widget.viewModel.canNavigate) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || widget.viewModel.canNavigate) return;
        final route = ModalRoute.of(context);
        if (route != null && route.isActive) {
          Navigator.of(context).removeRoute(route);
        }
      });
    }
    setState(() {});
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final displayed = vm.displayedSnapshot;
    final slides = [
      if (vm.canNavigate && displayed != null)
        for (final (index, slide) in displayed.slides.indexed)
          if (slide != null &&
              (!_favoritesOnly || vm.isFavorite(index)) &&
              ('${index + 1}'.startsWith(_query) ||
                  slide.title.toLowerCase().contains(_query)))
            (index: index, title: slide.title, url: slide.url),
    ];
    final size = MediaQuery.sizeOf(context);
    return AlertDialog(
      title: const Text('Ir para um slide'),
      content: SizedBox(
        width: (size.width * .85).clamp(280.0, 760.0),
        height: (size.height * .72).clamp(220.0, 560.0),
        child: LayoutBuilder(
          builder: (context, bounds) {
            final search = bounds.maxHeight >= 140;
            final searchField = TextField(
              decoration: const InputDecoration(
                labelText: 'Número ou título',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
            );
            final favoritesChip = FilterChip(
              label: Text('Favoritos (${vm.favoriteSlides.length})'),
              selected: _favoritesOnly,
              onSelected: (selected) =>
                  setState(() => _favoritesOnly = selected),
            );
            return Column(
              children: [
                if (search) ...[
                  if (bounds.maxWidth >= 440)
                    Row(
                      children: [
                        Expanded(child: searchField),
                        const SizedBox(width: 8),
                        favoritesChip,
                      ],
                    )
                  else ...[
                    searchField,
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: favoritesChip,
                    ),
                  ],
                  const SizedBox(height: 12),
                ],
                Expanded(
                  child: slides.isEmpty
                      ? Center(
                          child: Text(
                            _favoritesOnly && _query.isEmpty
                                ? 'Nenhum slide marcado como favorito.'
                                : 'Nenhum slide encontrado.',
                          ),
                        )
                      : GridView.builder(
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 200,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10,
                                childAspectRatio: 1.18,
                              ),
                          itemCount: slides.length,
                          itemBuilder: (context, index) {
                            final slide = slides[index];
                            return _SlidePickerCard(
                              index: slide.index,
                              title: slide.title,
                              url: slide.url,
                              selected: displayed?.slideIndex == slide.index,
                              favorite: vm.isFavorite(slide.index),
                              onToggleFavorite: () =>
                                  vm.toggleFavorite(slide.index),
                              onTap: () => Navigator.pop(context, slide.index),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fechar'),
        ),
      ],
    );
  }
}

class _SlidePickerCard extends StatelessWidget {
  const _SlidePickerCard({
    required this.index,
    required this.title,
    required this.url,
    required this.selected,
    required this.favorite,
    required this.onToggleFavorite,
    required this.onTap,
  });

  final int index;
  final String title;
  final String url;
  final bool selected;
  final bool favorite;
  final VoidCallback onToggleFavorite;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final caption = '${index + 1}. $title';
    final borderColor = selected
        ? theme.colorScheme.primary
        : isDark
        ? palette.darkBorder
        : palette.border;
    final cardBackground = selected
        ? theme.colorScheme.primaryContainer
        : isDark
        ? palette.darkSurface
        : palette.canvas;
    final captionColor = selected
        ? theme.colorScheme.onPrimaryContainer
        : theme.colorScheme.onSurface;
    final frameBackground = isDark ? palette.dark : Colors.white;
    final placeholderColor = isDark ? palette.darkText : palette.muted;

    return Stack(
      fit: StackFit.expand,
      children: [
        Semantics(
          button: true,
          selected: selected,
          label: caption,
          child: Material(
            color: cardBackground,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: borderColor, width: selected ? 2 : 1),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: frameBackground,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isDark ? palette.darkBorder : palette.border,
                              width: .5,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(7.5),
                            child: Image.network(
                              '$url?thumb=1',
                              fit: BoxFit.contain,
                              cacheWidth: 320,
                              excludeFromSemantics: true,
                              loadingBuilder: (context, child, progress) =>
                                  progress == null
                                  ? child
                                  : ColoredBox(
                                      color: frameBackground,
                                      child: Center(
                                        child: Icon(
                                          Icons.image_outlined,
                                          size: 24,
                                          color: placeholderColor.withValues(
                                            alpha: .45,
                                          ),
                                        ),
                                      ),
                                    ),
                              errorBuilder: (context, error, stack) =>
                                  ColoredBox(
                                    color: frameBackground,
                                    child: Center(
                                      child: Icon(
                                        Icons.broken_image_outlined,
                                        size: 24,
                                        color: placeholderColor.withValues(
                                          alpha: .65,
                                        ),
                                      ),
                                    ),
                                  ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: captionColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 4,
          right: 4,
          child: Material(
            type: MaterialType.transparency,
            child: IconButton(
              onPressed: onToggleFavorite,
              tooltip: favorite
                  ? 'Remover dos favoritos'
                  : 'Marcar para revisar depois',
              constraints: const BoxConstraints.tightFor(width: 32, height: 32),
              padding: EdgeInsets.zero,
              iconSize: 18,
              style: IconButton.styleFrom(
                backgroundColor: (isDark ? palette.darkSurface : Colors.white)
                    .withValues(alpha: 0.85),
              ),
              icon: Icon(
                favorite ? Icons.star : Icons.star_border,
                color: favorite ? const Color(0xFFF59E0B) : placeholderColor,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

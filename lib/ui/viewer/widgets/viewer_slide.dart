import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/ui/app_theme.dart';
import '../../../domain/entities/laser.dart';
import '../../../domain/entities/slide_annotation.dart';
import '../../../domain/entities/viewer_snapshot.dart';
import '../../widgets/laser_overlay.dart';
import '../../widgets/whiteboard.dart';
import '../../widgets/slide_annotation_overlay.dart';

class ViewerSlideImage extends StatefulWidget {
  const ViewerSlideImage({
    super.key,
    required this.snapshot,
    required this.laser,
    this.annotations,
    required this.showLaser,
    this.captureKey,
  });

  final ViewerSnapshot snapshot;
  final ValueListenable<LaserMark?> laser;
  final ValueListenable<Map<String, List<SlideAnnotation>>>? annotations;
  final bool showLaser;
  final GlobalKey? captureKey;

  @override
  State<ViewerSlideImage> createState() => _ViewerSlideImageState();
}

class _ViewerSlideImageState extends State<ViewerSlideImage> {
  int _reloadAttempt = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _prefetch();
    });
  }

  @override
  void didUpdateWidget(ViewerSlideImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.snapshot.instance != widget.snapshot.instance ||
        oldWidget.snapshot.revision != widget.snapshot.revision ||
        oldWidget.snapshot.position != widget.snapshot.position) {
      _prefetch();
    }
  }

  void _prefetch() {
    if (widget.snapshot.isBlack) return;
    for (final url in {
      ...widget.snapshot.neighbors.map((frame) => frame.url),
      ...widget.snapshot.preload,
    }) {
      precacheImage(NetworkImage(url), context, onError: (error, stack) {});
    }
  }

  Future<void> _reload(String url) async {
    await NetworkImage(url).evict();
    if (mounted && widget.snapshot.currentFrame?.url == url) {
      setState(() => _reloadAttempt++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.snapshot;
    if (snapshot.isWhiteboard && !snapshot.isBlack) {
      final frame = whiteboardFrameFor(snapshot.whiteboardPage);
      return Semantics(
        container: true,
        explicitChildNodes: true,
        child: Center(
          child: AspectRatio(
            aspectRatio: whiteboardSize.aspectRatio,
            child: Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  key: widget.captureKey,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Whiteboard(
                        background: snapshot.whiteboardBackground,
                        backgroundImage: snapshot.whiteboardImage == null
                            ? null
                            : Image.network(
                                snapshot.whiteboardImage!.url,
                                fit: BoxFit.contain,
                                excludeFromSemantics: true,
                              ),
                        backgroundImagePlacement:
                            snapshot.whiteboardImagePlacement,
                      ),
                      if (widget.annotations case final annotations?)
                        ValueListenableBuilder(
                          valueListenable: annotations,
                          builder: (context, marks, _) =>
                              SlideAnnotationOverlay(
                                slideSize: whiteboardSize,
                                marks: marks[frame] ?? const [],
                                exposeTextSemantics: true,
                              ),
                        ),
                    ],
                  ),
                ),
                if (widget.showLaser)
                  LaserOverlay(
                    position: widget.laser,
                    slideSize: whiteboardSize,
                    smoothMovement: true,
                  ),
              ],
            ),
          ),
        ),
      );
    }
    final slide = snapshot.currentFrame;
    final label = snapshot.isBlack
        ? 'Tela preta ativada pelo apresentador'
        : 'Slide ${snapshot.slideIndex + 1} de ${snapshot.slides.length}${snapshot.current!.stepCount > 1 ? ', etapa ${snapshot.stepIndex}' : ''}: ${snapshot.current!.title}';
    if (snapshot.isBlack) {
      return Semantics(
        container: true,
        label: label,
        image: true,
        child: const ColoredBox(
          color: Colors.black,
          child: SizedBox.expand(),
        ),
      );
    }
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            key: widget.captureKey,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Semantics(
                  container: true,
                  label: label,
                  image: true,
                  child: ColoredBox(
                    color: Colors.black,
                    child: Image.network(
                      slide!.url,
                      key: ValueKey((
                        snapshot.instance,
                        snapshot.version,
                        _reloadAttempt,
                      )),
                      gaplessPlayback: true,
                      fit: BoxFit.contain,
                      excludeFromSemantics: true,
                      loadingBuilder: (context, child, progress) =>
                          progress == null
                          ? child
                          : Stack(
                              alignment: Alignment.center,
                              children: [
                                child,
                                const CircularProgressIndicator(
                                  semanticsLabel: 'Carregando slide',
                                ),
                              ],
                            ),
                      errorBuilder: (context, error, stack) => Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Não foi possível carregar este slide.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppPalette.of(context).darkText,
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () => _reload(slide.url),
                                icon: const Icon(Icons.refresh),
                                label: const Text('Tentar carregar novamente'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (widget.annotations case final annotations?)
                  ValueListenableBuilder(
                    valueListenable: annotations,
                    builder: (context, marks, _) => SlideAnnotationOverlay(
                      slideSize: Size(
                        slide.width.toDouble(),
                        slide.height.toDouble(),
                      ),
                      marks: marks[slide.url] ?? const [],
                      exposeTextSemantics: true,
                    ),
                  ),
              ],
            ),
          ),
          if (widget.showLaser)
            LaserOverlay(
              key: ValueKey((snapshot.instance, snapshot.revision)),
              position: widget.laser,
              smoothMovement: true,
              slideSize: Size(
                slide.width.toDouble(),
                slide.height.toDouble(),
              ),
            ),
        ],
      ),
    );
  }
}

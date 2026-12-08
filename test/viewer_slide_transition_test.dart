import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/domain/entities/laser.dart';
import 'package:local_presenter/domain/entities/viewer_snapshot.dart';
import 'package:local_presenter/ui/viewer/widgets/viewer_slide.dart';

void main() {
  testWidgets('keeps the previous slide while the next image loads', (
    tester,
  ) async {
    const firstUrl = 'http://example.test/slides/deck/first.png';
    const secondUrl = 'http://example.test/slides/deck/second.png';
    final first = Completer<ImageInfo>();
    final second = Completer<ImageInfo>();
    final cache = PaintingBinding.instance.imageCache;
    cache.clear();
    cache.putIfAbsent(
      const NetworkImage(firstUrl),
      () => OneFrameImageStreamCompleter(first.future),
    );
    cache.putIfAbsent(
      const NetworkImage(secondUrl),
      () => OneFrameImageStreamCompleter(second.future),
    );
    addTearDown(cache.clear);
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(Colors.red, BlendMode.src);
    final picture = recorder.endRecording();
    final image = await picture.toImage(1, 1);
    picture.dispose();
    final laser = ValueNotifier<LaserMark?>(null);
    addTearDown(laser.dispose);
    ViewerSnapshot snapshot(int index, {bool black = false}) => ViewerSnapshot(
      instance: 'presenter',
      revision: index,
      status: 'presenting',
      isBlack: black,
      slideIndex: index,
      title: 'Aula',
      version: 'deck',
      slides: const [
        ViewerSlide(url: firstUrl, title: 'Primeiro', width: 1, height: 1),
        ViewerSlide(url: secondUrl, title: 'Segundo', width: 1, height: 1),
      ],
    );
    Widget view(ViewerSnapshot value) => MaterialApp(
      home: Scaffold(
        body: ViewerSlideImage(snapshot: value, laser: laser, showLaser: false),
      ),
    );
    await tester.pumpWidget(view(snapshot(0)));
    first.complete(ImageInfo(image: image));
    await tester.pump();
    await tester.pump();
    expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
    await tester.pumpWidget(view(snapshot(1)));
    expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
    await tester.pumpWidget(view(snapshot(1, black: true)));
    expect(find.byType(RawImage), findsNothing);
    second.complete(ImageInfo(image: image.clone()));
    await tester.pumpWidget(const SizedBox());
    image.dispose();
  });
}

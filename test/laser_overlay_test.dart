import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/domain/entities/laser.dart';
import 'package:local_presenter/ui/widgets/laser_overlay.dart';
import 'package:local_presenter/ui/widgets/laser_trail.dart';

void main() {
  testWidgets('remote laser keeps moving smoothly when its target changes', (
    tester,
  ) async {
    LaserMark mark(double x) => LaserMark(x: x, y: .5);
    final position = ValueNotifier<LaserMark?>(mark(.2));
    addTearDown(position.dispose);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 200,
            height: 100,
            child: LaserOverlay(
              position: position,
              slideSize: const Size(200, 100),
              smoothMovement: true,
            ),
          ),
        ),
      ),
    );
    final marker = find.byType(LaserMarker);
    final left = tester.getTopLeft(find.byType(LaserOverlay)).dx;
    double markerX() => tester.getCenter(marker).dx - left;
    expect(markerX(), 40);
    expect(marker, paintsExactlyCountTimes(#drawCircle, 1));

    position.value = mark(.8);
    await tester.pump();
    expect(markerX(), 40);
    await tester.pump(const Duration(milliseconds: 25));
    final earlyX = markerX();
    expect(earlyX, inExclusiveRange(40, 100));
    await tester.pump(const Duration(milliseconds: 25));
    final beforeTurn = markerX();
    expect(beforeTurn, inExclusiveRange(earlyX, 150));

    position.value = mark(.3);
    await tester.pump();
    expect(markerX(), closeTo(beforeTurn, .01));
    await tester.pump(const Duration(milliseconds: 4));
    expect(markerX(), greaterThan(beforeTurn));
    await tester.pump(const Duration(milliseconds: 50));
    expect(markerX(), inExclusiveRange(60, beforeTurn));
    await tester.pumpAndSettle();
    expect(markerX(), closeTo(60, .01));

    position.value = mark(.8);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    position.value = null;
    await tester.pump();
    expect(marker, findsNothing);

    position.value = mark(.3);
    await tester.pump();
    expect(markerX(), 60);

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    position.value = mark(.7);
    await tester.pump();
    expect(markerX(), 140);
  });

  testWidgets('trail joins only one drag and expires after release', (
    tester,
  ) async {
    final position = ValueNotifier<LaserMark?>(null);
    addTearDown(position.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 200,
            height: 100,
            child: LaserOverlay(
              position: position,
              slideSize: const Size(200, 100),
            ),
          ),
        ),
      ),
    );
    final trail = find.descendant(
      of: find.byType(LaserTrail),
      matching: find.byType(CustomPaint),
    );
    position.value = const LaserMark(x: .2, y: .5, stroke: 1);
    position.value = const LaserMark(x: .4, y: .5, stroke: 2);
    await tester.pump();
    expect(trail, findsNothing);
    position.value = const LaserMark(x: .8, y: .5, stroke: 2);
    await tester.pump();
    expect(
      trail,
      paints..line(p1: const Offset(80, 50), p2: const Offset(160, 50)),
    );
    position.value = const LaserMark(x: .9, y: .5);
    await tester.pump(const Duration(milliseconds: 500));
    expect(trail, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 501));
    expect(trail, findsNothing);
    expect(find.byType(LaserMarker), findsOneWidget);

    position.value = const LaserMark(x: .2, y: .5, stroke: 3);
    position.value = const LaserMark(x: .4, y: .5, stroke: 3);
    await tester.pump();
    expect(trail, findsOneWidget);
    position.value = null;
    await tester.pump();
    expect(trail, findsNothing);
  });

  testWidgets('trail joins have the same opacity as the line', (tester) async {
    final position = ValueNotifier<LaserMark?>(null);
    addTearDown(position.dispose);
    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: boundaryKey,
            child: SizedBox(
              width: 200,
              height: 100,
              child: LaserTrail(position: position),
            ),
          ),
        ),
      ),
    );
    position.value = const LaserMark(x: .2, y: .5, stroke: 1);
    position.value = const LaserMark(x: .5, y: .5, stroke: 1);
    position.value = const LaserMark(x: .8, y: .5, stroke: 1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    final boundary =
        boundaryKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final pixels = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      int alpha(int x) => pixels.getUint8((50 * 200 + x) * 4 + 3);
      expect(alpha(70), greaterThan(0));
      expect(alpha(100), closeTo(alpha(70), 2));
      image.dispose();
    });
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'arrow points left with its tip anchored to the laser coordinate',
    (tester) async {
      final position = ValueNotifier<LaserMark?>(
        const LaserMark(
          x: .5,
          y: .5,
          appearance: (
            shape: LaserShape.arrow,
            color: LaserColor.red,
            size: LaserSize.normal,
          ),
        ),
      );
      addTearDown(position.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 200,
              height: 100,
              child: LaserOverlay(
                position: position,
                slideSize: const Size(200, 100),
              ),
            ),
          ),
        ),
      );
      final marker = find.byType(LaserMarker);
      final flip = tester.widget<Transform>(
        find.descendant(of: marker, matching: find.byType(Transform)).first,
      );
      expect(flip.transform.entry(0, 0), -1);
      expect(flip.transform.entry(1, 1), 1);
      expect(
        tester.getTopLeft(marker) + const Offset(3.5, 3.5),
        tester.getCenter(find.byType(LaserOverlay)),
      );
    },
  );
}

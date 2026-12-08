import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/core/ui/app_theme.dart';
import 'package:local_presenter/ui/presenter/widgets/lesson_stopwatch.dart';

Widget _wrap(Widget child, {bool dark = false}) => MaterialApp(
  theme: appTheme(dark: dark),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('displays current wall clock alongside elapsed stopwatch', (
    tester,
  ) async {
    final fixedNow = DateTime(2026, 5, 10, 14, 35);
    await tester.pumpWidget(_wrap(LessonStopwatch(now: () => fixedNow)));

    expect(find.text('14:35'), findsOneWidget);
    expect(find.text('00:00'), findsOneWidget);

    final clockText = tester.widget<Text>(find.text('14:35'));
    final stopwatchText = tester.widget<Text>(find.text('00:00'));
    expect(clockText.style?.fontFeatures, contains(const FontFeature.tabularFigures()));
    expect(
      stopwatchText.style?.fontFeatures,
      contains(const FontFeature.tabularFigures()),
    );

    await tester.pump(const Duration(seconds: 5));
    expect(find.text('00:05'), findsOneWidget);
  });

  testWidgets('setting preset, custom, and removing goal via menu works', (
    tester,
  ) async {
    final fixedNow = DateTime(2026, 5, 10, 9, 5);
    await tester.pumpWidget(_wrap(LessonStopwatch(now: () => fixedNow)));

    expect(find.text('09:05'), findsOneWidget);
    expect(find.text('00:00'), findsOneWidget);

    // Select 50 min preset from the menu.
    await tester.tap(find.byTooltip('Definir meta de duração'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('30 min'), findsOneWidget);
    expect(find.text('45 min'), findsOneWidget);
    expect(find.text('50 min'), findsOneWidget);
    expect(find.text('60 min'), findsOneWidget);
    expect(find.text('90 min'), findsOneWidget);
    expect(find.text('Personalizar…'), findsOneWidget);
    expect(find.text('Remover meta'), findsNothing);

    await tester.tap(find.text('50 min'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('/ 50:00'), findsOneWidget);
    expect(find.byTooltip('Faltam 50 min'), findsOneWidget);

    // Open menu again -> Personalizar… and set 75 min (1:15:00).
    await tester.tap(find.byTooltip('Alterar meta de duração'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Remover meta'), findsOneWidget);
    await tester.tap(find.text('Personalizar…'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.enterText(find.byType(TextField), '75');
    await tester.tap(find.text('Definir'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('/ 1:15:00'), findsOneWidget);

    // Remove goal via menu.
    await tester.tap(find.byTooltip('Alterar meta de duração'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Remover meta'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('/ '), findsNothing);
    expect(find.byTooltip('Definir meta de duração'), findsOneWidget);
  });

  testWidgets('activates amber warning styling in the last 5 minutes', (
    tester,
  ) async {
    final fixedNow = DateTime(2026, 5, 10, 14, 35);
    await tester.pumpWidget(
      _wrap(
        LessonStopwatch(
          now: () => fixedNow,
          initialGoal: const Duration(minutes: 50),
        ),
      ),
    );

    // Normal state at 00:00 (remaining 50 min > 5 min): no warning pill.
    expect(
      find.byKey(const ValueKey('lesson_stopwatch_goal_pill')),
      findsNothing,
    );

    // Advance to 46 min elapsed (remaining 4 min <= 5 min): warning pill active.
    await tester.pump(const Duration(minutes: 46));
    expect(find.text('46:00 / 50:00'), findsOneWidget);
    expect(find.byTooltip('Faltam 4 min'), findsOneWidget);

    final pill = tester.widget<Container>(
      find.byKey(const ValueKey('lesson_stopwatch_goal_pill')),
    );
    final decoration = pill.decoration! as BoxDecoration;
    expect(decoration.color, AppColors.warningSurface);

    final readout = tester.widget<Text>(find.text('46:00 / 50:00'));
    expect(readout.style?.color, AppColors.warning);
    expect(readout.semanticsLabel, contains('Atenção'));
    expect(readout.semanticsLabel, contains('Faltam 4 min'));
  });

  testWidgets('activates warning styling in dark theme with dark palette', (
    tester,
  ) async {
    final fixedNow = DateTime(2026, 5, 10, 19, 10);
    await tester.pumpWidget(
      _wrap(
        LessonStopwatch(
          now: () => fixedNow,
          initialGoal: const Duration(minutes: 30),
        ),
        dark: true,
      ),
    );

    await tester.pump(const Duration(minutes: 26));
    final pill = tester.widget<Container>(
      find.byKey(const ValueKey('lesson_stopwatch_goal_pill')),
    );
    final decoration = pill.decoration! as BoxDecoration;
    expect(decoration.color, AppColors.warningDarkSurface);

    final readout = tester.widget<Text>(find.text('26:00 / 30:00'));
    expect(readout.style?.color, AppColors.warningDark);
  });

  testWidgets('activates danger styling when goal is reached and exceeded', (
    tester,
  ) async {
    final fixedNow = DateTime(2026, 5, 10, 14, 35);
    await tester.pumpWidget(
      _wrap(
        LessonStopwatch(
          now: () => fixedNow,
          initialGoal: const Duration(minutes: 50),
        ),
      ),
    );

    // Exact goal reached (50:00).
    await tester.pump(const Duration(minutes: 50));
    expect(find.text('50:00 / 50:00'), findsOneWidget);
    expect(find.byTooltip('Meta atingida'), findsOneWidget);

    var readout = tester.widget<Text>(find.text('50:00 / 50:00'));
    expect(readout.style?.color, AppColors.danger);
    expect(readout.semanticsLabel, contains('Meta atingida'));

    final pill = tester.widget<Container>(
      find.byKey(const ValueKey('lesson_stopwatch_goal_pill')),
    );
    final decoration = pill.decoration! as BoxDecoration;
    expect(decoration.color, AppColors.danger.withValues(alpha: 0.12));

    // Exceeded by 2 minutes (52:00).
    await tester.pump(const Duration(minutes: 2));
    expect(find.text('52:00 / 50:00'), findsOneWidget);
    expect(find.byTooltip('Meta ultrapassada em 2 min'), findsOneWidget);

    readout = tester.widget<Text>(find.text('52:00 / 50:00'));
    expect(readout.style?.color, AppColors.danger);
    expect(readout.semanticsLabel, contains('Tempo excedido'));
  });

  testWidgets(
    'pause, resume, and reset work while wall clock keeps updating when paused',
    (tester) async {
      var currentTime = DateTime(2026, 5, 10, 14, 35);
      await tester.pumpWidget(_wrap(LessonStopwatch(now: () => currentTime)));

      await tester.pump(const Duration(seconds: 10));
      expect(find.text('00:10'), findsOneWidget);
      expect(find.text('14:35'), findsOneWidget);

      // Pause stopwatch.
      await tester.tap(find.byTooltip('Pausar cronômetro'));
      await tester.pump();
      expect(find.byTooltip('Retomar cronômetro'), findsOneWidget);

      // Advance wall clock while paused -> clock MUST update, elapsed stays 00:10.
      currentTime = DateTime(2026, 5, 10, 14, 36);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('14:36'), findsOneWidget);
      expect(find.text('00:10'), findsOneWidget);

      // Resume stopwatch -> elapsed advances again.
      await tester.tap(find.byTooltip('Retomar cronômetro'));
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('00:14'), findsOneWidget);

      // Reset stopwatch -> returns to 00:00 and keeps running.
      await tester.tap(find.byTooltip('Zerar cronômetro'));
      await tester.pump();
      expect(find.text('00:00'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('00:03'), findsOneWidget);
    },
  );

  testWidgets('fits in narrow 242px LivePanel card without overflowing', (
    tester,
  ) async {
    final fixedNow = DateTime(2026, 5, 10, 14, 35);
    await tester.pumpWidget(
      _wrap(
        SizedBox(
          width: 242,
          child: LessonStopwatch(
            now: () => fixedNow,
            initialGoal: const Duration(minutes: 90),
          ),
        ),
      ),
    );

    await tester.pump(const Duration(hours: 1, minutes: 26));
    expect(find.text('1:26:00 / 1:30:00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/core/ui/app_theme.dart';
import 'package:local_presenter/data/repositories/settings/appearance_settings.dart';
import 'package:local_presenter/domain/entities/appearance_theme.dart';
import 'package:local_presenter/domain/entities/presentation.dart';
import 'package:local_presenter/ui/presenter/widgets/appearance_settings_panel.dart';
import 'package:local_presenter/ui/presenter/widgets/import_panel.dart';
import 'package:local_presenter/ui/presenter/widgets/sharing_panel.dart';
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  testWidgets('import and sharing surfaces follow the presenter appearance', (
    tester,
  ) async {
    Future<void> render(Widget page, {required bool dark}) => tester.pumpWidget(
      MaterialApp(
        theme: presenterTheme(appearance: AppearanceTheme.standard, dark: dark),
        home: Scaffold(body: page),
      ),
    );
    final import = ImportPanel(
      recents: const [],
      busy: false,
      progress: const ImportProgress(0, 0),
      ended: false,
      onChoose: () {},
      onDemo: () {},
      onPaths: (_) {},
      onCancel: () {},
      onOpenRecent: (_) {},
      onRemoveRecent: (_) {},
    );
    final sharing = SharingPanel(
      url: 'http://192.168.0.1:8080/',
      title: 'Aula',
      connections: 0,
      onBack: () {},
      onNetwork: () {},
    );
    for (final dark in [false, true]) {
      await render(import, dark: dark);
      await tester.pumpAndSettle();
      final theme = Theme.of(tester.element(find.byType(ImportPanel)));
      final surface = theme.colorScheme.surface;
      expect(theme.brightness, dark ? Brightness.dark : Brightness.light);
      expect(
        find.descendant(
          of: find.byType(ImportPanel),
          matching: find.byWidgetPredicate(
            (widget) => widget is Material && widget.color == surface,
          ),
        ),
        findsWidgets,
      );
      await render(sharing, dark: dark);
      await tester.pumpAndSettle();
      final qr = find.byType(QrImageView);
      expect(tester.widget<QrImageView>(qr).backgroundColor, Colors.white);
      expect(
        find.ancestor(
          of: qr,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Container &&
                widget.decoration is BoxDecoration &&
                (widget.decoration! as BoxDecoration).color == surface,
          ),
        ),
        findsOneWidget,
      );
    }
  });

  testWidgets(
    'theme grid previews, applies immediately, and retries a failed save',
    (tester) async {
      var attempts = 0;
      AppearanceTheme? applied;
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: AppearanceSettingsPanel(
                current: AppearanceTheme.standard,
                onApply: (theme) async {
                  if (++attempts == 1) throw Exception('save failed');
                  applied = theme;
                },
              ),
            ),
          ),
        ),
      );
      for (final theme in AppearanceTheme.values) {
        expect(find.text(theme.label), findsOneWidget);
      }
      expect(find.text('Telão'), findsOneWidget);
      expect(find.text('Painel'), findsOneWidget);

      await tester.tap(find.text(AppearanceTheme.graphiteLime.label));
      await tester.pumpAndSettle();

      expect(applied, isNull);
      expect(
        find.text('Não foi possível salvar o tema. Tente novamente.'),
        findsOneWidget,
      );
      final retry = find.widgetWithText(TextButton, 'Tentar novamente');
      expect(retry, findsOneWidget);

      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(applied, AppearanceTheme.graphiteLime);
      expect(
        find.text('Não foi possível salvar o tema. Tente novamente.'),
        findsNothing,
      );
    },
  );
  test('defaults to indigo and restores the last saved theme', () async {
    final directory = await Directory.systemTemp.createTemp('appearance_test_');
    addTearDown(() => directory.delete(recursive: true));
    final settings = AppearanceSettings(
      directoryProvider: () async => directory,
    );
    addTearDown(settings.dispose);

    await settings.load();
    expect(settings.value, AppearanceTheme.indigoCyan);
    final changes = <AppearanceTheme>[];
    settings.addListener(() => changes.add(settings.value));
    await Future.wait([
      settings.select(AppearanceTheme.plumLavender),
      settings.selectPanelDark(true),
      settings.select(AppearanceTheme.steelOrange),
    ]);
    expect(changes, [
      AppearanceTheme.plumLavender,
      AppearanceTheme.steelOrange,
    ]);

    final reopened = AppearanceSettings(
      directoryProvider: () async => directory,
    );
    addTearDown(reopened.dispose);
    await reopened.load();
    expect(reopened.value, AppearanceTheme.steelOrange);
    expect(reopened.panelDark.value, isTrue);
    await reopened.selectPanelDark(false);
    await settings.load();
    expect(settings.panelDark.value, isFalse);
    await File('${directory.path}/appearance-theme.txt')
        .writeAsString('unknown');
    await reopened.load();
    expect(reopened.value, AppearanceTheme.indigoCyan);
  });

  test('light and dark contexts use the selected theme roles', () {
    expect(AppearanceTheme.values.length, 8);
    for (final appearance in AppearanceTheme.values) {
      final palette = AppPalette.forTheme(appearance);
      final light = appTheme(appearance: appearance);
      final dark = appTheme(appearance: appearance, dark: true);
      final darkPanel = presenterTheme(appearance: appearance, dark: true);
      expect(
        light.colorScheme.primary,
        palette.action,
        reason: appearance.label,
      );
      expect(
        dark.colorScheme.primary,
        palette.accent,
        reason: appearance.label,
      );
      expect(dark.scaffoldBackgroundColor, palette.dark);
      expect(darkPanel.colorScheme.surface, palette.dark);
      expect(darkPanel.extension<AppPalette>()?.ink, Colors.white);
      expect(darkPanel.extension<AppPalette>()?.action, palette.accent);
    }
  });
}

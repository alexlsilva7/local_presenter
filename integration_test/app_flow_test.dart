import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:local_presenter/config/presenter_dependencies.dart';
import 'package:local_presenter/core/ui/app_theme.dart';
import 'package:local_presenter/data/repositories/presentation/presentation_repository.dart';
import 'package:local_presenter/domain/entities/presentation.dart';
import 'package:local_presenter/domain/entities/appearance_theme.dart';
import 'package:local_presenter/data/repositories/settings/appearance_settings.dart';
import 'package:local_presenter/data/repositories/settings/recent_presentations.dart';
import 'package:local_presenter/main.dart' as app;
import 'package:local_presenter/ui/presenter/presenter_view_model.dart';
import 'package:local_presenter/ui/presenter/widgets/slide_preview.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:screen_retriever/screen_retriever.dart';

class SingleDisplay extends ScreenRetrieverPlatform {
  SingleDisplay(this.display);
  final Display display;
  @override
  Future<Display> getPrimaryDisplay() async => display;
  @override
  Future<List<Display>> getAllDisplays() async => [display];
  @override
  Stream<Map<String, dynamic>> get onScreenEventReceiver =>
      const Stream.empty();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Windows: PDF import, images, cancellation, sharing and presenter controls',
    (tester) async {
      // Real multi-engine checks use the standalone native runner. The Flutter
      // test wrapper cannot bootstrap the app's entry point in another engine.
      final originalScreens = ScreenRetrieverPlatform.instance;
      ScreenRetrieverPlatform.instance = SingleDisplay(
        await screenRetriever.getPrimaryDisplay(),
      );
      addTearDown(() => ScreenRetrieverPlatform.instance = originalScreens);
      final historyDir = await Directory.systemTemp.createTemp(
        'presenter_history_',
      );
      addTearDown(() => historyDir.delete(recursive: true));
      final history = FileRecentPresentations(
        directoryProvider: () async => historyDir,
      );
      final appearance = AppearanceSettings(
        directoryProvider: () async => historyDir,
      );
      await app.runPresenter(
        recentPresentations: history,
        appearanceSettings: appearance,
      );
      await tester.pumpAndSettle();
      final vm = presenterInjector.get<PresenterViewModel>();
      final repo = presenterInjector.get<PresentationRepository>();
      expect(appearance.value, AppearanceTheme.indigoCyan);
      expect(find.text('Apresentaqui'), findsOneWidget);
      await tester.tap(find.byTooltip('Configurações'));
      await tester.pumpAndSettle();
      expect(find.text('Aparência'), findsOneWidget);
      for (final theme in AppearanceTheme.values) {
        expect(find.text(theme.label), findsOneWidget);
      }
      final changed = Completer<void>();
      void onChanged() => changed.complete();
      appearance.addListener(onChanged);
      await tester.runAsync(() async {
        await tester.tap(find.text(AppearanceTheme.graphiteLime.label));
        await changed.future.timeout(const Duration(seconds: 5));
      });
      appearance.removeListener(onChanged);
      await tester.pumpAndSettle();
      expect(appearance.value, AppearanceTheme.graphiteLime);
      await tester.tap(find.byTooltip('Fechar configurações'));
      await tester.pumpAndSettle();
      expect(find.text('Configurações'), findsNothing);
      final presenterContext = tester.element(find.text('Apresentaqui'));
      expect(
        AppPalette.of(presenterContext).appearance,
        AppearanceTheme.graphiteLime,
      );
      final restoredAppearance = AppearanceSettings(
        directoryProvider: () async => historyDir,
      );
      await tester.runAsync(restoredAppearance.load);
      expect(restoredAppearance.value, AppearanceTheme.graphiteLime);
      restoredAppearance.dispose();
      await tester.runAsync(() async {
        await vm.importPaths([File('test/fixtures/sample.pdf').absolute.path]);
        expect(vm.presentation!.slides.first.preparation!.result, true);
        expect(vm.presentation!.slides.last.preparation!.result, isNull);
      });
      await tester.pumpAndSettle();
      expect(vm.error, isNull);
      expect(vm.presentation!.slides.length, 2);
      expect(
        vm.presentation!.slides.first.width,
        greaterThan(vm.presentation!.slides.first.height),
      );
      expect(
        vm.presentation!.slides.last.height,
        greaterThan(vm.presentation!.slides.last.width),
      );
      expect(vm.presentation!.slides.first.preparation!.result, true);
      expect(
        await tester.runAsync(
          () => vm.presentation!.slides.last.preparation!.ready,
        ),
        true,
      );
      // The fixture paints the entire page green. A larger output bitmap with
      // an unscaled PDF leaves this corner white even though dimensions match.
      for (final slide in vm.presentation!.slides) {
        final codec = await ui.instantiateImageCodec(
          await File(slide.path).readAsBytes(),
        );
        final frame = await codec.getNextFrame();
        final pixels = (await frame.image.toByteData())!;
        final offset =
            ((slide.height - 20) * slide.width + slide.width - 20) * 4;
        expect(pixels.getUint8(offset), closeTo(36, 2));
        expect(pixels.getUint8(offset + 1), closeTo(92, 2));
        expect(pixels.getUint8(offset + 2), closeTo(66, 2));
        frame.image.dispose();
        codec.dispose();
      }
      expect(vm.panel, PresenterPanel.live);
      expect(vm.snapshot.status, PresentationStatus.local);
      await tester.tap(find.byTooltip('Reorganizar slides'));
      await tester.pumpAndSettle();
      expect(vm.panel, PresenterPanel.reorder);
      await tester.tap(find.byType(SlidePreview).first);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Fechar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Voltar à apresentação'));
      await tester.pumpAndSettle();
      final previous = vm.presentation;
      await tester.runAsync(
        () => vm.importPaths([File('test/fixtures/invalid.pdf').absolute.path]),
      );
      await tester.pumpAndSettle();
      expect(vm.error, isNotNull);
      expect(vm.presentation, same(previous));
      vm.clearError();
      final images = previous!.slides.map((s) => s.path).toList();
      await tester.runAsync(() => vm.importPaths(images));
      await tester.pumpAndSettle();
      expect(vm.error, isNull);
      expect(vm.presentation!.slides.length, 2);
      for (var index = 0; index < images.length; index++) {
        expect(
          await File(vm.presentation!.slides[index].path).readAsBytes(),
          await File(images[index]).readAsBytes(),
        );
      }
      final beforeOrder = vm.presentation!.slides.first;
      await tester.tap(find.byTooltip('Reorganizar slides'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Mover slide 1 para depois'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Voltar à apresentação'));
      await tester.pumpAndSettle();
      expect(vm.presentation!.slides.last, same(beforeOrder));
      final valid = vm.presentation;
      await tester.runAsync(() async {
        final operation = repo.importFiles(images, (progress) {
          if (progress.completed == 0) repo.cancelImport();
        });
        expect((await operation).isError(), isTrue);
      });
      expect(vm.presentation, same(valid));
      expect(find.byTooltip('Iniciar compartilhamento'), findsOneWidget);
      await tester.runAsync(vm.openForAudience);
      await tester.pumpAndSettle();
      expect(vm.isRunning, isTrue);
      expect(vm.url, startsWith('http://'));
      expect(vm.url, endsWith('/'));
      expect(vm.panel, PresenterPanel.sharing);
      expect(vm.snapshot.status, PresentationStatus.presenting);
      expect(vm.snapshot.slideIndex, 1);
      final endpoint = Uri.parse(
        'http://127.0.0.1:${vm.port}/api/presentation',
      );
      Future<Map<String, dynamic>> readAudience() async {
        final client = HttpClient();
        try {
          final response = await (await client.getUrl(endpoint)).close();
          return jsonDecode(await utf8.decoder.bind(response).join())
              as Map<String, dynamic>;
        } finally {
          client.close(force: true);
        }
      }

      final publicState = (await tester.runAsync(readAudience))!;
      expect(publicState['status'], 'presenting');
      expect(publicState['slideIndex'], 1);
      expect(find.text('0 conexões ativas'), findsOneWidget);
      expect(find.text('Copiar endereço'), findsOneWidget);
      expect(
        tester.widget<QrImageView>(find.byType(QrImageView)).semanticsLabel,
        'QR Code para abrir ${vm.url}',
      );
      await tester.tap(find.text('Voltar à apresentação'));
      await tester.pumpAndSettle();
      expect(vm.panel, PresenterPanel.live);
      expect(find.byTooltip('Reorganizar slides'), findsNothing);
      vm.selectSlide(0);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Próximo'));
      await tester.pumpAndSettle();
      expect(vm.snapshot.slideIndex, 1);
      await tester.tap(find.text('Anterior'));
      await tester.pumpAndSettle();
      expect(vm.snapshot.slideIndex, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(vm.snapshot.slideIndex, 1);
      await tester.tap(find.byType(SlidePreview).first);
      await tester.pumpAndSettle();
      expect(vm.snapshot.slideIndex, 0);
      await tester.tap(
        find.ancestor(
          of: find.text('Tela preta'),
          matching: find.byWidgetPredicate(
            (widget) => widget is OutlinedButton,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(vm.snapshot.isBlack, isTrue);
      vm.toggleBlack();
      await tester.tap(find.byTooltip('Encerrar apresentação'));
      await tester.pumpAndSettle();
      expect(find.text('Encerrar a apresentação?'), findsOneWidget);
      await tester.tap(
        find.widgetWithText(FilledButton, 'Encerrar apresentação'),
      );
      await tester.pumpAndSettle();
      expect(vm.snapshot.status, PresentationStatus.ended);
      expect(vm.isRunning, isTrue);
      expect(vm.panel, PresenterPanel.home);
      expect(find.text('Arquivos recentes'), findsOneWidget);
      final reopened = FileRecentPresentations(
        directoryProvider: () async => historyDir,
      );
      final persisted = (await tester.runAsync(reopened.load))!;
      expect(persisted, hasLength(2));
      expect(persisted.first.paths, images);
      expect(persisted.last.paths.single, endsWith('sample.pdf'));
      expect(find.text('sample.pdf'), findsOneWidget);
      final ended = (await tester.runAsync(readAudience))!;
      expect(ended['status'], 'ended');
      await tester.runAsync(() => vm.openRecent(vm.recents.last));
      await tester.pumpAndSettle();
      expect(vm.snapshot.status, PresentationStatus.local);
      expect(await tester.runAsync(readAudience), ended);
      await tester.runAsync(vm.openForAudience);
      await tester.pumpAndSettle();
      expect((await tester.runAsync(readAudience))!['status'], 'presenting');
      await tester.runAsync(vm.stopSharing);
      await tester.pumpAndSettle();
      expect(vm.snapshot.status, PresentationStatus.local);
      expect(vm.panel, PresenterPanel.live);
      expect(vm.isRunning, isFalse);
      expect(tester.takeException(), isNull);
      const realPdf = String.fromEnvironment('PDF_REGRESSION_PATH');
      if (realPdf.isNotEmpty) {
        await tester.runAsync(() => vm.importPaths([realPdf]));
        await tester.pumpAndSettle();
        expect(vm.error, isNull);
        final output = Directory('build/verification');
        await output.create(recursive: true);
        await File(vm.presentation!.slides.first.path)
            .copy('${output.path}/pdf-regression-slide.png');
      }
      await tester.runAsync(() async {
        await vm.shutdown();
      });
    },
  );
}

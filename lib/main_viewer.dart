import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:web/web.dart' as web;

import 'config/viewer_dependencies.dart';
import 'core/ui/app_theme.dart';
import 'domain/entities/appearance_theme.dart';
import 'ui/viewer/viewer_view.dart';
import 'ui/viewer/viewer_view_model.dart';
import 'ui/widgets/brand.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Bound decoded images in memory. The browser can revalidate evicted slides
  // with the server using their ETags.
  PaintingBinding.instance.imageCache.maximumSize = 8;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 64 * 1024 * 1024;
  setupViewerDependencies(Uri.base);
  runApp(const ViewerApp());
}

class ViewerApp extends StatefulWidget {
  const ViewerApp({super.key});

  @override
  State<ViewerApp> createState() => _ViewerAppState();
}

class _ViewerAppState extends State<ViewerApp> {
  final _viewModel = viewerInjector.get<ViewerViewModel>();
  AppearanceTheme _appearance = AppearanceTheme.standard;

  @override
  void initState() {
    super.initState();
    _viewModel.addListener(_updateAppearance);
    _updateAppearance();
  }

  void _updateAppearance() {
    final next = _viewModel.snapshot?.appearance ?? AppearanceTheme.standard;
    if (next == _appearance) return;
    final rgb = AppPalette.forTheme(next).dark.toARGB32() & 0xffffff;
    web.document
        .getElementById('apresentaqui-theme')
        ?.setAttribute('content', '#${rgb.toRadixString(16).padLeft(6, '0')}');
    setState(() => _appearance = next);
  }

  @override
  void dispose() {
    _viewModel.removeListener(_updateAppearance);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '$appName · Acompanhar',
    color: AppPalette.forTheme(_appearance).dark,
    debugShowCheckedModeBanner: false,
    themeAnimationDuration: Duration.zero,
    theme: appTheme(dark: true, appearance: _appearance),
    locale: const Locale('pt', 'BR'),
    supportedLocales: const [Locale('pt', 'BR')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: ViewerView(viewModel: _viewModel),
  );
}

import 'dart:io';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:window_manager/window_manager.dart';

import 'config/presenter_dependencies.dart';
import 'core/ui/app_theme.dart';
import 'data/repositories/settings/appearance_settings.dart';
import 'ui/widgets/brand.dart';
import 'data/repositories/settings/invitation_monitor_preference.dart';
import 'data/repositories/settings/recent_presentations.dart';
import 'data/services/invitation/invitation_window_receiver.dart';
import 'data/services/invitation/invitation_window_service.dart';
import 'diagnostics/self_check.dart';
import 'ui/invitation/invitation_window_view.dart';
import 'ui/presenter/presenter_view.dart';
import 'ui/presenter/presenter_view_model.dart';
import 'data/services/projection/projection_receiver_service.dart';
import 'data/repositories/projection/projection_receiver_repository.dart';
import 'ui/projection/projection_view.dart';
import 'ui/projection/projection_view_model.dart';

Future<void> main([List<String> arguments = const []]) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (arguments.isNotEmpty && arguments.first == '--self-check') {
    if (arguments.length != 3) exit(64);
    exit(await runSelfCheck(arguments[1], arguments[2]));
  }
  final controller = await WindowController.fromCurrentEngine();
  if (controller.arguments.isNotEmpty) {
    final definition = jsonDecode(controller.arguments);
    if (definition case {'type': invitationWindowType}) {
      final receiver = InvitationWindowReceiver(controller);
      await receiver.initialize();
      runApp(
        ValueListenableBuilder(
          valueListenable: receiver.appearance,
          child: InvitationWindowView(
            address: receiver.address,
            onNextMonitor: receiver.nextMonitor,
            onClose: receiver.close,
          ),
          builder: (context, appearance, invitation) => MaterialApp(
            title: '$appName · QR Code',
            debugShowCheckedModeBanner: false,
            themeAnimationDuration: Duration.zero,
            theme: appTheme(dark: true, appearance: appearance),
            home: invitation,
          ),
        ),
      );
      return;
    }
    if (definition case {
      'type': 'projection',
      'managerId': final String managerId,
    }) {
      final receiver = ProjectionReceiverRepository(
        ProjectionReceiverService(
          controller,
          WindowController.fromWindowId(managerId),
        ),
      );
      runApp(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: appTheme(),
          home: ProjectionView(viewModel: ProjectionViewModel(receiver)),
        ),
      );
      return;
    }
    await windowManager.ensureInitialized();
    await windowManager.close();
    return;
  }
  final initialPaths = [
    for (final arg in arguments)
      if (arg.isNotEmpty && !arg.startsWith('-')) arg,
  ];
  await runPresenter(initialPaths: initialPaths);
}

Future<void> runPresenter({
  RecentPresentations? recentPresentations,
  InvitationMonitorPreference? invitationMonitorPreference,
  AppearanceSettings? appearanceSettings,
  List<String> initialPaths = const [],
}) async {
  await windowManager.ensureInitialized();
  await windowManager.setPreventClose(true);
  final appearance = appearanceSettings ?? AppearanceSettings();
  await appearance.load();
  setupPresenterDependencies(
    appearance: appearance,
    recentPresentations: recentPresentations,
    invitationMonitorPreference: invitationMonitorPreference,
  );
  runApp(PresenterApp(appearance: appearance, initialPaths: initialPaths));
}

class PresenterApp extends StatefulWidget {
  const PresenterApp({
    super.key,
    required this.appearance,
    this.initialPaths = const [],
  });
  final AppearanceSettings appearance;
  final List<String> initialPaths;
  @override
  State<PresenterApp> createState() => _PresenterAppState();
}

class _PresenterAppState extends State<PresenterApp> with WindowListener {
  bool _closing = false;
  final _navigatorKey = GlobalKey<NavigatorState>();
  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowBlur() =>
      presenterInjector.get<PresenterViewModel>().clearLaser();

  @override
  void onWindowClose() async {
    if (_closing) return;
    _closing = true;
    final vm = presenterInjector.get<PresenterViewModel>();
    if (vm.isSharing || vm.projectionOpen) {
      try {
        final context = _navigatorKey.currentContext;
        if (context == null) {
          _closing = false;
          return;
        }
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Encerrar aplicativo?'),
            content: ListenableBuilder(
              listenable: vm,
              builder: (context, _) => Text(
                vm.connections == 1
                    ? 'Há 1 conexão ativa. Encerrar o aplicativo?'
                    : 'Há ${vm.connections} conexões ativas. Encerrar o aplicativo?',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Encerrar'),
              ),
            ],
          ),
        );
        if (confirmed != true) {
          _closing = false;
          return;
        }
      } catch (error, stack) {
        debugPrint('Não foi possível confirmar o encerramento: $error\n$stack');
        _closing = false;
        return;
      }
    }
    try {
      await vm.shutdown();
      await windowManager.setPreventClose(false);
      await windowManager.destroy();
    } catch (error, stack) {
      debugPrint('Não foi possível encerrar o aplicativo: $error\n$stack');
      // An unresponsive projection must not trap the user in the application.
      // Skip releasing its files; terminating the process closes every HWND.
      await windowManager.setPreventClose(false);
      await windowManager.destroy();
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.appearance,
    child: PresenterView(
      viewModel: presenterInjector.get<PresenterViewModel>(),
      initialPaths: widget.initialPaths,
    ),
    builder: (context, appearance, presenter) => ValueListenableBuilder(
      valueListenable: widget.appearance.panelDark,
      builder: (context, dark, _) => MaterialApp(
        navigatorKey: _navigatorKey,
        title: appName,
        debugShowCheckedModeBanner: false,
        themeAnimationDuration: Duration.zero,
        theme: presenterTheme(appearance: appearance, dark: dark),
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: presenter,
      ),
    ),
  );
}

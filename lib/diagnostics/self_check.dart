import 'dart:convert';
import 'dart:io';

import '../data/repositories/presentation/presentation_repository_impl.dart';
import '../data/services/import/slide_import_service.dart';
import '../data/services/server/lan_server_service.dart';
import '../domain/entities/audience_navigation.dart';

/// Installation diagnostic: exercises the shipped engine, PDF renderer and
/// embedded viewer without opening the presenter UI or needing the Flutter SDK.
Future<int> runSelfCheck(String inputPath, String reportPath) async {
  final repository = PresentationRepositoryImpl(SlideImportService());
  final server = LanServerService(repository);
  final client = HttpClient();
  final report = <String, Object?>{'result': 'failed'};
  try {
    final imported = await repository.importFiles([inputPath], (_) {});
    final deck = imported.getOrNull();
    if (deck == null) throw imported.exceptionOrNull()!;
    repository.start();
    repository.setNavigation(AudienceNavigation.free);
    await server.start(preferredPort: 0);
    final origin = 'http://127.0.0.1:${server.port}';
    final checks = <String, int>{};
    for (final route in [
      '/',
      '/flutter_bootstrap.js',
      '/canvaskit/canvaskit.wasm',
      '/slides/${deck.version}/${deck.slides.first.fileName}',
      '/slides/${deck.version}/${deck.slides.last.frames.last.fileName}',
    ]) {
      final response = await (await client.getUrl(Uri.parse('$origin$route')))
          .close();
      if (response.statusCode != 200) {
        throw StateError('$route: HTTP ${response.statusCode}');
      }
      var bytes = 0;
      await for (final chunk in response) {
        bytes += chunk.length;
      }
      if (bytes == 0) throw StateError('Empty resource: $route');
      checks[route] = bytes;
    }
    repository.setNavigation(AudienceNavigation.live);
    final socket = await WebSocket.connect('ws://127.0.0.1:${server.port}/ws');
    final state =
        jsonDecode(await socket.first as String) as Map<String, dynamic>;
    await socket.close();
    if (state['status'] != 'presenting') {
      throw StateError('Invalid initial presentation state');
    }
    final animated = deck.slides.indexWhere((slide) => slide.frames.length > 1);
    if (animated >= 0) {
      repository.selectSlide(animated);
    }
    repository.next();
    final nextSocket = await WebSocket.connect(
      'ws://127.0.0.1:${server.port}/ws',
    );
    final nextState =
        jsonDecode(await nextSocket.first as String) as Map<String, dynamic>;
    await nextSocket.close();
    if (nextState['stepIndex'] != repository.snapshot.stepIndex ||
        nextState['slideIndex'] != repository.snapshot.slideIndex) {
      throw StateError('The late viewer did not receive the current step');
    }
    report.addAll({
      'result': 'passed',
      'slides': deck.slides.length,
      'frames': deck.slides.fold<int>(
        0,
        (sum, slide) => sum + slide.frames.length,
      ),
      'stepsPerSlide': deck.slides
          .map((slide) => slide.frames.length - 1)
          .toList(),
      'stepIndex': nextState['stepIndex'],
      'dimensions': [
        for (final slide in deck.slides) [slide.width, slide.height],
      ],
      'resources': checks,
      'websocket': state['status'],
      'executable': Platform.resolvedExecutable,
      'workingDirectory': Directory.current.path,
    });
    return 0;
  } catch (error, stack) {
    report.addAll({'error': error.toString(), 'stack': stack.toString()});
    return 1;
  } finally {
    client.close(force: true);
    await server.stop();
    await repository.close();
    await File(reportPath)
        .writeAsString(const JsonEncoder.withIndent('  ').convert(report));
  }
}

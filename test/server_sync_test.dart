import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/data/repositories/presentation/presentation_repository_impl.dart';
import 'package:local_presenter/data/repositories/projection/projection_repository.dart';
import 'package:local_presenter/data/repositories/settings/laser_preferences.dart';
import 'package:local_presenter/data/repositories/sharing/sharing_repository_impl.dart';
import 'package:local_presenter/data/repositories/viewer/viewer_repository_impl.dart';
import 'package:local_presenter/data/services/import/slide_import_service.dart';
import 'package:local_presenter/data/services/network/network_service.dart';
import 'package:local_presenter/data/services/server/lan_server_service.dart';
import 'package:local_presenter/data/services/viewer/viewer_connection_service.dart';
import 'package:local_presenter/domain/entities/laser.dart';
import 'package:local_presenter/domain/entities/classroom_tools.dart';
import 'package:local_presenter/domain/entities/presentation.dart';
import 'package:local_presenter/domain/entities/audience_navigation.dart';
import 'package:local_presenter/domain/entities/appearance_theme.dart';
import 'package:local_presenter/domain/entities/projection.dart';
import 'package:local_presenter/domain/entities/slide_annotation.dart';
import 'package:local_presenter/data/services/viewer/audience_snapshot_decoder.dart';
import 'package:local_presenter/ui/presenter/presenter_view_model.dart';
import 'package:local_presenter/ui/viewer/widgets/viewer_slide.dart';
import 'package:local_presenter/ui/widgets/whiteboard.dart';
import 'package:result_dart/result_dart.dart';

class FixtureImporter extends SlideImportService {
  FixtureImporter(this.deck);
  final Presentation deck;
  @override
  Future<Presentation> demo(void Function(ImportProgress) progress) async =>
      deck;
}

class _FakeNetworkService extends NetworkService {
  @override
  Future<List<NetworkAddress>> addresses() async => const [
    NetworkAddress('Wi-Fi', '127.0.0.1'),
  ];
}

class _FakeProjectionRepository extends ChangeNotifier
    implements ProjectionRepository {
  @override
  List<ProjectionMonitor> get monitors => const [];
  @override
  String? get selectedMonitorId => null;
  @override
  bool get isOpen => true;
  @override
  bool get busy => false;
  @override
  String? get warning => null;
  @override
  VoidCallback? onToggleInvitation;
  @override
  void setInvitation({required ProjectionInvitationMode mode, String? url}) {}
  @override
  Future<void> initialize() async {}
  @override
  Future<void> refreshMonitors() async {}
  @override
  AsyncResult<Unit> selectMonitor(String id) async => const Success(unit);
  @override
  AsyncResult<Unit> open() async => const Success(unit);
  @override
  AsyncResult<Unit> close() async => const Success(unit);
  @override
  Future<void> shutdown() async {}
}

class _FakeLaserPreferences implements LaserPreferences {
  LaserSettings stored = const LaserSettings();
  @override
  Future<LaserSettings> load() async => stored;
  @override
  Future<void> save(LaserSettings settings) async {
    stored = settings;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  test(
    'appearance changes reach current and late viewers at the same revision',
    () async {
      final appearance = ValueNotifier(AppearanceTheme.indigoCyan);
      final repo = PresentationRepositoryImpl(SlideImportService());
      final server = LanServerService(
        repo,
        appearance: appearance,
        loadViewer: () async => {'flutter_bootstrap.js': Uint8List(0)},
      );
      addTearDown(() async {
        await server.stop();
        server.dispose();
        await repo.close();
        appearance.dispose();
      });
      await server.start(preferredPort: 0);
      final address = 'ws://127.0.0.1:${server.port}/ws';
      final socket = await WebSocket.connect(address);
      final messages = StreamIterator<dynamic>(socket);
      addTearDown(() async {
        await messages.cancel();
        await socket.close();
      });
      Future<Map<String, dynamic>> next() async {
        expect(
          await messages.moveNext().timeout(const Duration(seconds: 5)),
          isTrue,
        );
        return jsonDecode(messages.current as String) as Map<String, dynamic>;
      }

      final initial = AudienceSnapshotDecoder.decode(await next());
      expect(initial.appearance, AppearanceTheme.indigoCyan);
      appearance.value = AppearanceTheme.graphiteLime;
      final updated = AudienceSnapshotDecoder.decode(await next());
      expect(updated.appearance, AppearanceTheme.graphiteLime);
      expect(updated.revision, initial.revision);
      expect(updated.position, initial.position);

      final late = await WebSocket.connect(address);
      addTearDown(late.close);
      final lateMessage =
          jsonDecode(await late.first as String) as Map<String, dynamic>;
      expect(
        AudienceSnapshotDecoder.decode(lateMessage).appearance,
        AppearanceTheme.graphiteLime,
      );
      lateMessage.remove('appearance');
      expect(
        AudienceSnapshotDecoder.decode(lateMessage).appearance,
        AppearanceTheme.indigoCyan,
      );
    },
  );
  test(
    'remote preview serves the current local slide and rejects old frames',
    () async {
      final dir = await Directory.systemTemp.createTemp('remote_preview_');
      final file = await File('${dir.path}/slide.png').writeAsBytes([1, 2, 3]);
      final deck = Presentation(
        version: 'deck',
        title: 'Aula',
        directory: dir.path,
        slides: [
          Slide(
            fileName: 'slide.png',
            path: file.path,
            width: 1,
            height: 1,
            title: 'Um',
          ),
          Slide(
            fileName: 'slide.png',
            path: file.path,
            width: 1,
            height: 1,
            title: 'Dois',
          ),
        ],
      );
      final repo = PresentationRepositoryImpl(FixtureImporter(deck));
      final server = LanServerService(
        repo,
        loadViewer: () async => {'flutter_bootstrap.js': Uint8List(0)},
      );
      final client = HttpClient();
      addTearDown(() async {
        client.close(force: true);
        await server.stop();
        await repo.close();
        await dir.delete(recursive: true);
      });
      await repo.loadDemo((_) {}, presentLocally: true);
      await server.start(preferredPort: 0);

      Future<HttpClientResponse> get(String key, {String? token}) async {
        final queryParams = <String, String>{'frame': key};
        if (token != null) queryParams['token'] = token;
        final uri = Uri.http(
          '127.0.0.1:${server.port}',
          '/remote/preview',
          queryParams,
        );
        final request = await client.getUrl(uri);
        return request.close();
      }

      final unauth = await get('deck:0:0');
      expect(unauth.statusCode, 401);
      await unauth.drain<void>();

      server.enableRemote();
      final token = server.remoteToken!;

      final noToken = await get('deck:0:0');
      expect(noToken.statusCode, 401);
      await noToken.drain<void>();

      final image = await get('deck:0:0', token: token);
      expect(image.statusCode, 200);
      expect(
        await image.fold<List<int>>([], (bytes, chunk) => bytes..addAll(chunk)),
        [1, 2, 3],
      );
      repo.next();
      final stale = await get('deck:0:0', token: token);
      expect(stale.statusCode, 404);
      await stale.drain<void>();
      final current = await get('deck:1:0', token: token);
      expect(current.statusCode, 200);
      await current.drain<void>();
      repo.toggleBlack();
      final hidden = await get('deck:1:0', token: token);
      expect(hidden.statusCode, 404);
      await hidden.drain<void>();
    },
  );
  test('remote link requires token and controls the local presentation with rich state and whiteboard', () async {
    final deck = Presentation(
      version: 'remote',
      title: 'Aula',
      directory: '',
      slides: [
        const Slide(
          fileName: 'one',
          path: '',
          width: 1,
          height: 1,
          title: 'Um',
          notes: 'Nota privada',
        ),
        const Slide(
          fileName: 'two',
          path: '',
          width: 1,
          height: 1,
          title: 'Dois',
        ),
      ],
    );
    final repo = PresentationRepositoryImpl(FixtureImporter(deck));
    final server = LanServerService(
      repo,
      loadViewer: () async => {'flutter_bootstrap.js': Uint8List(0)},
    );
    final client = HttpClient();
    addTearDown(() async {
      client.close(force: true);
      await server.stop();
      await repo.close();
    });
    await repo.loadDemo((_) {}, presentLocally: true);
    await server.start(preferredPort: 0);
    final origin = 'http://127.0.0.1:${server.port}';
    Future<(int, String)> request(
      String path, {
      String? body,
      String? tokenHeader,
    }) async {
      final req = await client.openUrl(
        body == null ? 'GET' : 'POST',
        Uri.parse('$origin$path'),
      );
      if (tokenHeader != null) {
        req.headers.set('X-Remote-Token', tokenHeader);
      }
      if (body != null) req.write(body);
      final response = await req.close();
      return (response.statusCode, await utf8.decoder.bind(response).join());
    }

    // 1. Sem enableRemote(): rotas /remote retornam 401
    expect((await request('/remote')).$1, 401);
    expect((await request('/remote/state')).$1, 401);
    expect(
      (await request('/remote/command', body: '{"action":"next"}')).$1,
      401,
    );
    expect((await request('/remote/preview?frame=remote:0:0')).$1, 401);

    server.enableRemote();
    final initialToken = server.remoteToken;
    expect(initialToken, isNotNull);
    expect(initialToken!.length, 24);

    // Sem token ou com token inválido, continua 401
    expect((await request('/remote')).$1, 401);
    expect((await request('/remote/state')).$1, 401);
    expect(
      (await request('/remote/state', tokenHeader: 'invalid-token')).$1,
      401,
    );

    // 2. Com token válido via header X-Remote-Token
    final stateHeader = await request(
      '/remote/state',
      tokenHeader: initialToken,
    );
    expect(stateHeader.$1, 200);
    final stateData = jsonDecode(stateHeader.$2) as Map<String, dynamic>;
    expect(stateData['position'], 'Slide 1 de 2');
    expect(stateData['title'], 'Aula');
    expect(stateData['notes'], 'Nota privada');
    expect(stateData['slideIndex'], 0);
    expect(stateData['slideCount'], 2);
    expect(stateData['stepIndex'], 0);
    expect(stateData['stepCount'], 1);
    expect(stateData['nextLabel'], 'Slide 2');

    // Com token válido via query ?token=
    final stateQuery = await request('/remote/state?token=$initialToken');
    expect(stateQuery.$1, 200);
    expect((await request('/remote?token=$initialToken')).$1, 200);
    final initialPage = await client.getUrl(
      Uri.parse('$origin/remote?token=$initialToken'),
    );
    final initialResponse = await initialPage.close();
    final sessionCookie = initialResponse.cookies.singleWhere(
      (cookie) => cookie.name == 'remote_session',
    );
    expect(sessionCookie.httpOnly, isTrue);
    await initialResponse.drain<void>();
    final reload = await client.getUrl(Uri.parse('$origin/remote'));
    reload.cookies.add(sessionCookie);
    final reloadResponse = await reload.close();
    expect(reloadResponse.statusCode, 200);
    await reloadResponse.drain<void>();
    final protectedState = await client.getUrl(
      Uri.parse('$origin/remote/state'),
    );
    protectedState.cookies.add(sessionCookie);
    final protectedResponse = await protectedState.close();
    expect(protectedResponse.statusCode, 401);
    await protectedResponse.drain<void>();

    // POST /remote/command com token válido
    expect(
      (await request(
        '/remote/command',
        body: '{"action":"next"}',
        tokenHeader: initialToken,
      )).$1,
      200,
    );
    expect(repo.snapshot.slideIndex, 1);

    // Validar ação whiteboard no POST /remote/command
    expect(repo.snapshot.isWhiteboard, isFalse);
    expect(
      (await request(
        '/remote/command',
        body: '{"action":"whiteboard"}',
        tokenHeader: initialToken,
      )).$1,
      200,
    );
    expect(repo.snapshot.isWhiteboard, isTrue);
    Future<int> command(Map<String, Object?> payload) async => (await request(
      '/remote/command',
      body: jsonEncode(payload),
      tokenHeader: initialToken,
    )).$1;
    expect(await command({'action': 'whiteboardAddPage'}), 200);
    expect(repo.snapshot.whiteboardPage, 1);
    expect(await command({'action': 'whiteboardPage', 'value': 0}), 200);
    expect(repo.snapshot.whiteboardPage, 0);
    expect(await command({'action': 'whiteboardPage', 'value': 4}), 400);
    expect(
      await command({'action': 'laser', 'x': .5, 'y': .5, 'mode': 'spotlight'}),
      200,
    );
    expect(repo.laser.value!.appearance.shape, LaserShape.spotlight);
    expect(await command({'action': 'timerStart', 'seconds': 300}), 200);
    expect(await command({'action': 'timerPause'}), 200);
    expect(repo.classroom.timer!.status, TimerStatus.paused);
    expect(await command({'action': 'timerResume'}), 200);
    expect(await command({'action': 'timerAddMinute'}), 200);
    expect(await command({'action': 'pollStart', 'preset': 'yesNo'}), 200);
    expect(await command({'action': 'pollProjection', 'value': true}), 200);
    expect(repo.classroom.poll!.showResultsOnProjection, isTrue);
    expect(await command({'action': 'pollClose'}), 200);
    expect(repo.classroom.poll!.isOpen, isFalse);
    expect(await command({'action': 'pollReopen'}), 200);
    expect(repo.classroom.poll!.isOpen, isTrue);

    expect(
      (await request(
        '/remote/command',
        body: '{"action":"whiteboard","value":false}',
        tokenHeader: initialToken,
      )).$1,
      200,
    );
    expect(repo.snapshot.isWhiteboard, isFalse);

    repo.toggleSlideHidden(0);
    final hiddenState = await request(
      '/remote/state',
      tokenHeader: initialToken,
    );
    final visibleSlides = (jsonDecode(hiddenState.$2) as Map)['slides'] as List;
    expect(visibleSlides.map((slide) => (slide as Map)['index']), [1]);
    expect(await command({'action': 'goToSlide', 'value': 0}), 400);
    expect(await command({'action': 'stopwatchRunning', 'value': false}), 200);
    expect(repo.classroom.lessonClock.running, isFalse);
    expect(await command({'action': 'stopwatchGoal', 'value': 50}), 200);
    expect(repo.classroom.lessonClock.goal, const Duration(minutes: 50));
    expect(await command({'action': 'stopwatchReset'}), 200);
    expect(repo.classroom.lessonClock.elapsed, Duration.zero);

    // 3. regenerateRemoteToken invalida token anterior
    server.regenerateRemoteToken();
    final staleReload = await client.getUrl(Uri.parse('$origin/remote'));
    staleReload.cookies.add(sessionCookie);
    final staleResponse = await staleReload.close();
    expect(staleResponse.statusCode, 401);
    await staleResponse.drain<void>();
    final newToken = server.remoteToken;
    expect(newToken, isNotNull);
    expect(newToken, isNot(initialToken));

    expect((await request('/remote/state', tokenHeader: initialToken)).$1, 401);
    expect((await request('/remote/state', tokenHeader: newToken)).$1, 200);

    // 4. disableRemote invalida o token
    server.disableRemote();
    expect((await request('/remote/state', tokenHeader: newToken)).$1, 401);

    repo.end();
    expect((await request('/remote/state')).$1, 401);
  });
  test('viewer assets negotiate gzip for GET and HEAD', () async {
    final payload = Uint8List.fromList(
      utf8.encode('console.log("offline");' * 100),
    );
    final compressed = Uint8List.fromList(gzip.encode(payload));
    final repo = PresentationRepositoryImpl(
      FixtureImporter(
        const Presentation(
          version: 'gzip',
          title: 'Gzip',
          directory: '',
          slides: [],
        ),
      ),
    );
    final server = LanServerService(
      repo,
      loadViewer: () async => {
        'flutter_bootstrap.js': payload,
        'flutter_bootstrap.js.gz': compressed,
      },
    );
    final client = HttpClient()..autoUncompress = false;
    addTearDown(() async {
      client.close(force: true);
      await server.stop();
      await repo.close();
    });
    await server.start(preferredPort: 0);
    final uri = Uri.parse(
      'http://127.0.0.1:${server.port}/flutter_bootstrap.js',
    );
    for (final (method, accepted, expected) in [
      ('GET', 'gzip', true),
      ('HEAD', 'gzip', true),
      ('GET', 'gzip;q=0, *;q=1', false),
    ]) {
      final request = await client.openUrl(method, uri);
      request.headers.set(HttpHeaders.acceptEncodingHeader, accepted);
      final response = await request.close();
      expect(response.statusCode, 200);
      expect(response.headers.value(HttpHeaders.varyHeader), 'accept-encoding');
      expect(
        response.headers.value(HttpHeaders.contentEncodingHeader),
        expected ? 'gzip' : null,
      );
      expect(
        response.contentLength,
        expected ? compressed.length : payload.length,
      );
      final received = await response.expand((chunk) => chunk).toList();
      if (method == 'HEAD') {
        expect(received, isEmpty);
      } else {
        expect(expected ? gzip.decode(received) : received, payload);
      }
    }
  });

  test(
    'gzip-only viewer assets start cleanly and decode transparently for non-gzip clients',
    () async {
      final payload = Uint8List.fromList(
        utf8.encode('console.log("gzip-only");' * 80),
      );
      final compressed = Uint8List.fromList(gzip.encode(payload));
      final repo = PresentationRepositoryImpl(
        FixtureImporter(
          const Presentation(
            version: 'gzip-only',
            title: 'GzipOnly',
            directory: '',
            slides: [],
          ),
        ),
      );
      final server = LanServerService(
        repo,
        loadViewer: () async => {'flutter_bootstrap.js.gz': compressed},
      );
      addTearDown(() async {
        await server.stop();
        await repo.close();
      });
      await server.start(preferredPort: 0);
      final client = HttpClient()..autoUncompress = false;
      addTearDown(() => client.close(force: true));
      final uri = Uri.parse(
        'http://127.0.0.1:${server.port}/flutter_bootstrap.js',
      );
      for (final (accepted, expectGzip) in [
        ('gzip', true),
        ('identity', false),
      ]) {
        final request = await client.getUrl(uri);
        request.headers.set(HttpHeaders.acceptEncodingHeader, accepted);
        final response = await request.close();
        expect(response.statusCode, 200);
        expect(
          response.headers.value(HttpHeaders.contentEncodingHeader),
          expectGzip ? 'gzip' : null,
        );
        expect(
          response.contentLength,
          expectGzip ? compressed.length : payload.length,
        );
        final received = await response.expand((chunk) => chunk).toList();
        expect(expectGzip ? gzip.decode(received) : received, payload);
      }
    },
  );

  test('ending a remote-only lesson closes the local server', () async {
    final repo = PresentationRepositoryImpl(
      FixtureImporter(
        const Presentation(
          version: 'remote-only',
          title: 'Aula',
          directory: '',
          slides: [
            Slide(
              fileName: 'slide.png',
              path: '',
              width: 1,
              height: 1,
              title: 'Um',
            ),
          ],
        ),
      ),
    );
    final server = LanServerService(
      repo,
      loadViewer: () async => {'flutter_bootstrap.js': Uint8List(0)},
    );
    final sharing = SharingRepositoryImpl(server, _FakeNetworkService());
    final projection = _FakeProjectionRepository();
    final vm = PresenterViewModel(repo, sharing, projection);
    addTearDown(() async {
      await vm.shutdown();
      projection.dispose();
    });
    await vm.demo();
    await vm.enableRemote();
    expect(vm.remoteEnabled, isTrue);
    expect(server.isRunning, isTrue);
    vm.end();
    expect(vm.showsAudienceEnding, isFalse);
    for (var attempt = 0; server.isRunning && attempt < 50; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(server.isRunning, isFalse);
  });

  test('LAN server syncs 30 viewers, late joins, black mode and end; viewer cannot control', () async {
    final dir = await Directory.systemTemp.createTemp('local_presenter_test_');
    final file = await File('${dir.path}/sample.png').writeAsBytes(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aZ0kAAAAASUVORK5CYII=',
      ),
    );
    final deck = Presentation(
      version: 'fixture',
      title: 'Test deck',
      directory: dir.path,
      slides: [
        for (var i = 0; i < 3; i++)
          Slide(
            fileName: '$i.png',
            path: file.path,
            width: 1,
            height: 1,
            title: 'Slide ${i + 1}',
          ),
      ],
    );
    final repo = PresentationRepositoryImpl(FixtureImporter(deck));
    final server = LanServerService(
      repo,
      loadViewer: () async => {
        'index.html': Uint8List.fromList(utf8.encode('<html>viewer</html>')),
        'flutter_bootstrap.js': Uint8List.fromList(
          utf8.encode('// local bootstrap'),
        ),
      },
    );
    final client = HttpClient();
    final sockets = <WebSocket>[];
    final streams = <StreamIterator<dynamic>>[];
    addTearDown(() async {
      for (final s in sockets) {
        unawaited(s.close());
      }
      await server.stop();
      client.close(force: true);
      await repo.close();
      await dir.delete(recursive: true);
    });
    await repo.loadDemo((_) {});
    repo.start();
    await server.start(preferredPort: 0);
    final origin = 'http://127.0.0.1:${server.port}';
    for (var i = 0; i < 30; i++) {
      final socket = await WebSocket.connect(
        'ws://127.0.0.1:${server.port}/ws',
      );
      sockets.add(socket);
      final stream = StreamIterator(socket);
      streams.add(stream);
      expect(await stream.moveNext(), isTrue);
      expect(jsonDecode(stream.current as String)['slideIndex'], 0);
      expect(jsonDecode(stream.current as String)['protocolVersion'], 1);
    }
    expect(server.connections, 30);
    final watch = Stopwatch()..start();
    repo.selectSlide(2);
    for (final stream in streams) {
      await stream.moveNext();
      expect(jsonDecode(stream.current as String)['slideIndex'], 2);
    }
    watch.stop();
    // An audience client sending a forged command must not mutate authoritative state.
    sockets.first.add(jsonEncode({'command': 'selectSlide', 'slideIndex': 0}));
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(repo.snapshot.slideIndex, 2);
    final late = await WebSocket.connect('ws://127.0.0.1:${server.port}/ws');
    sockets.add(late);
    final lateStream = StreamIterator(late);
    streams.add(lateStream);
    await lateStream.moveNext();
    expect(jsonDecode(lateStream.current as String)['slideIndex'], 2);
    final withLaser = await WebSocket.connect(
      'ws://127.0.0.1:${server.port}/ws?laser=1',
    );
    sockets.add(withLaser);
    final laserStream = StreamIterator(withLaser);
    await laserStream.moveNext();
    final revision = repo.snapshot.revision;
    withLaser.add(
      jsonEncode({
        'type': 'laser',
        'point': {'x': 0, 'y': 0},
      }),
    );
    repo.setLaser((x: .2, y: .6));
    await laserStream.moveNext();
    final laser = jsonDecode(laserStream.current as String);
    expect(laser['type'], 'laser');
    expect(laser['protocolVersion'], 1);
    expect(laser['revision'], revision);
    expect(laser['point'], {'x': .2, 'y': .6});
    repo.toggleBlack();
    for (final stream in streams) {
      await stream.moveNext();
      expect(jsonDecode(stream.current as String)['isBlack'], isTrue);
    }
    repo.end();
    for (final stream in streams) {
      await stream.moveNext();
      expect(jsonDecode(stream.current as String)['status'], 'ended');
    }
    final request = await client.getUrl(Uri.parse('$origin/'));
    final root = await request.close();
    expect(root.statusCode, 200);
    expect(await utf8.decodeStream(root), contains('viewer'));
    final image = await (await client.getUrl(
      Uri.parse('$origin/slides/fixture/0.png'),
    )).close();
    expect(image.statusCode, 404);
    await image.drain<void>();
    final invalid = await (await client.getUrl(
      Uri.parse('$origin/slides/fixture/pubspec.yaml'),
    )).close();
    expect(invalid.statusCode, 404);
    await invalid.drain<void>();
    final mutation = await (await client.postUrl(
      Uri.parse('$origin/api/presentation'),
    )).close();
    expect(mutation.statusCode, 405);
    await mutation.drain<void>();
    // Reconnecting must receive the current state rather than an old command history.
    await sockets.first.close();
    repo.start();
    repo.selectSlide(1);
    final reconnected = await WebSocket.connect(
      'ws://127.0.0.1:${server.port}/ws',
    );
    sockets.add(reconnected);
    final reconnectStream = StreamIterator(reconnected);
    await reconnectStream.moveNext();
    expect(jsonDecode(reconnectStream.current as String)['slideIndex'], 1);
    debugPrint(
      '30 local viewers acknowledged a slide in ${watch.elapsedMilliseconds} ms (loopback, not a Wi-Fi benchmark).',
    );
  }, timeout: const Timeout(Duration(seconds: 40)));

  test('binds next available port when default port is occupied', () async {
    final occupied = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    final repo = PresentationRepositoryImpl(
      FixtureImporter(
        const Presentation(
          version: 'empty',
          title: 'Empty',
          directory: '',
          slides: [],
        ),
      ),
    );
    final server = LanServerService(
      repo,
      loadViewer: () async => {'flutter_bootstrap.js': Uint8List(0)},
    );
    addTearDown(() async {
      await server.stop();
      await occupied.close(force: true);
      await repo.close();
    });
    await server.start(preferredPort: occupied.port);
    expect(server.port, greaterThan(occupied.port));
  });

  test(
    'LAN publishes and serves only the slides and steps allowed by the teacher',
    () async {
      final dir = await Directory.systemTemp.createTemp('audience_navigation_');
      final image = await File('${dir.path}/image.png').writeAsBytes([1, 2, 3]);
      final deck = Presentation(
        version: 'lesson',
        title: 'Aula',
        directory: dir.path,
        slides: [
          for (var slide = 0; slide < 9; slide++)
            Slide.withFrames(
              title: 'Slide ${slide + 1}',
              frames: [
                for (var step = 0; step < (slide == 7 ? 3 : 1); step++)
                  SlideFrame(
                    fileName: '$slide-$step.png',
                    path: image.path,
                    width: 1,
                    height: 1,
                  ),
              ],
            ),
        ],
      );
      final repo = PresentationRepositoryImpl(FixtureImporter(deck));
      final server = LanServerService(
        repo,
        loadViewer: () async => {'flutter_bootstrap.js': Uint8List(0)},
      );
      final client = HttpClient();
      addTearDown(() async {
        client.close(force: true);
        await server.stop();
        await repo.close();
        await dir.delete(recursive: true);
      });
      await repo.loadDemo((_) {});
      await server.start(preferredPort: 0);
      final origin = 'http://127.0.0.1:${server.port}';
      Future<HttpClientResponse> request(
        String method,
        String path, {
        String? etag,
      }) async {
        final request = await client.openUrl(method, Uri.parse('$origin$path'));
        if (etag != null) {
          request.headers.set(HttpHeaders.ifNoneMatchHeader, etag);
        }
        return request.close();
      }

      Future<HttpClientResponse> slideResponse(
        int slide,
        int step, {
        String method = 'GET',
        String? etag,
      }) => request(method, '/slides/lesson/$slide-$step.png', etag: etag);

      Future<int> slide(int slide, int step, {String method = 'GET'}) async {
        final response = await slideResponse(slide, step, method: method);
        expect(
          response.headers.value('Cache-Control'),
          response.statusCode == 200 ? 'private, no-cache' : 'no-store',
        );
        await response.drain<void>();
        return response.statusCode;
      }

      Future<Map<String, dynamic>> state() async {
        final response = await request('GET', '/api/presentation');
        expect(response.headers.value('Cache-Control'), 'no-store');
        final state = jsonDecode(await utf8.decodeStream(response));
        return state as Map<String, dynamic>;
      }

      Future<List<dynamic>> manifest() async =>
          (await state())['presentation']['slides'] as List;

      expect(await manifest(), isEmpty);
      expect(await slide(0, 0), 404);
      repo.setNavigation(AudienceNavigation.review);
      repo.start();
      repo.selectSlide(7);
      repo.next();
      repo.selectSlide(4);
      expect(repo.snapshot.navigation, AudienceNavigation.review);
      expect((await state())['preload'], [
        '/slides/lesson/5-0.png',
        '/slides/lesson/6-0.png',
        '/slides/lesson/7-0.png',
      ]);
      expect(repo.snapshot.furthest, (slideIndex: 7, stepIndex: 1));
      final released = await manifest();
      expect(released.length, 8);
      expect(released.last['frames'].length, 2);
      repo.selectSlide(7);
      expect((await state())['preload'], [
        '/slides/lesson/7-1.png',
        '/slides/lesson/7-2.png',
        '/slides/lesson/8-0.png',
      ]);
      expect(await slide(7, 2), 200);
      expect(await slide(8, 0), 200);
      repo.selectSlide(4);
      final allowed = await slideResponse(7, 1);
      expect(allowed.statusCode, 200);
      expect(allowed.headers.value('Cache-Control'), 'private, no-cache');
      final etag = allowed.headers.value('ETag')!;
      expect(await allowed.expand((bytes) => bytes).toList(), [1, 2, 3]);
      for (final method in ['GET', 'HEAD']) {
        final unchanged = await slideResponse(
          7,
          1,
          method: method,
          etag: '"another", W/$etag',
        );
        expect(unchanged.statusCode, 304);
        expect(unchanged.headers.value('Cache-Control'), 'private, no-cache');
        expect(unchanged.headers.value('ETag'), etag);
        expect(await unchanged.toList(), isEmpty);
      }
      final other = await slideResponse(4, 0, etag: etag);
      expect(other.statusCode, 200);
      expect(other.headers.value('ETag'), isNot(etag));
      await other.drain<void>();
      expect(await slide(7, 2), 404);
      expect(await slide(8, 0, method: 'HEAD'), 404);
      repo.toggleBlack();
      repo.selectSlide(8);
      expect(await manifest(), isEmpty);
      expect((await state())['preload'], isEmpty);
      expect(await slide(8, 0), 404);
      repo.selectSlide(4);
      repo.toggleBlack();
      expect(repo.snapshot.furthest, (slideIndex: 7, stepIndex: 1));
      repo.setNavigation(AudienceNavigation.free);
      expect((await manifest()).length, 9);
      expect(await slide(7, 2), 200);
      expect(await slide(8, 0, method: 'HEAD'), 200);
      repo.setNavigation(AudienceNavigation.review);
      expect(await slide(7, 2), 404);
      repo.setNavigation(AudienceNavigation.live);
      expect((await manifest()).single['index'], 4);
      expect((await state())['preload'], [
        '/slides/lesson/5-0.png',
        '/slides/lesson/6-0.png',
        '/slides/lesson/7-0.png',
      ]);
      expect(await slide(5, 0), 200);
      expect(await slide(7, 0, method: 'HEAD'), 200);
      expect(await slide(7, 1), 404);
      expect(await slide(4, 0), 200);
      final revoked = await slideResponse(7, 1, etag: etag);
      expect(revoked.statusCode, 404);
      expect(revoked.headers.value('Cache-Control'), 'no-store');
      expect(revoked.headers.value('ETag'), isNull);
      await revoked.drain<void>();
      repo.end();
      repo.waitForStart();
      repo.start();
      expect(repo.snapshot.navigation, AudienceNavigation.live);
      expect(repo.snapshot.furthest, (slideIndex: 0, stepIndex: 0));
    },
  );

  test('remote ws auth, connection isolation, and state broadcasts in local and presenting modes', () async {
    final dir = await Directory.systemTemp.createTemp('remote_ws_state_');
    final s00 = await File('${dir.path}/s0_0.png').writeAsBytes([10]);
    final s01 = await File('${dir.path}/s0_1.png').writeAsBytes([20]);
    final s10 = await File('${dir.path}/s1_0.png').writeAsBytes([30]);
    final deck = Presentation(
      version: 'v1',
      title: 'Aula Teste',
      directory: dir.path,
      slides: [
        Slide.withFrames(
          title: 'Slide Um',
          notes: 'Nota 1',
          frames: [
            SlideFrame(
              fileName: 's0_0.png',
              path: s00.path,
              width: 100,
              height: 100,
            ),
            SlideFrame(
              fileName: 's0_1.png',
              path: s01.path,
              width: 100,
              height: 100,
            ),
          ],
        ),
        Slide.withFrames(
          title: 'Slide Dois',
          frames: [
            SlideFrame(
              fileName: 's1_0.png',
              path: s10.path,
              width: 100,
              height: 100,
            ),
          ],
        ),
      ],
    );
    final appearance = ValueNotifier(AppearanceTheme.indigoCyan);
    var qrAvailable = true;
    var qrVisible = false;
    var laserApp = (
      shape: LaserShape.dot,
      color: LaserColor.lime,
      size: LaserSize.normal,
    );
    final repo = PresentationRepositoryImpl(FixtureImporter(deck));
    final server = LanServerService(
      repo,
      appearance: appearance,
      loadViewer: () async => {'flutter_bootstrap.js': Uint8List(0)},
      loadRemoteHtml: () async => '<html>remote-ok</html>',
      projectionQrState: () => (available: qrAvailable, visible: qrVisible),
      onToggleProjectionQr: () => qrVisible = !qrVisible,
      laserAppearance: () => laserApp,
    );
    final client = HttpClient();
    addTearDown(() async {
      client.close(force: true);
      await server.stop();
      server.dispose();
      await repo.close();
      appearance.dispose();
      await dir.delete(recursive: true);
    });

    await repo.loadDemo((_) {}, presentLocally: true);
    await server.start(preferredPort: 0);
    final origin = 'http://127.0.0.1:${server.port}';

    Future<int> status(String path) async {
      final req = await client.getUrl(Uri.parse('$origin$path'));
      final res = await req.close();
      await res.drain<void>();
      return res.statusCode;
    }

    expect(await status('/remote/ws'), 401);
    server.enableRemote();
    final token = server.remoteToken!;
    expect(await status('/remote/ws'), 401);
    expect(await status('/remote/ws?token=wrong'), 401);
    expect(await status('/remote/ws?token=$token'), 400);

    final htmlReq = await client.getUrl(
      Uri.parse('$origin/remote?token=$token'),
    );
    final htmlRes = await htmlReq.close();
    expect(htmlRes.statusCode, 200);
    expect(await utf8.decoder.bind(htmlRes).join(), '<html>remote-ok</html>');

    final socket = await WebSocket.connect(
      'ws://127.0.0.1:${server.port}/remote/ws?token=$token',
    );
    final messages = StreamIterator<dynamic>(socket);
    addTearDown(() async {
      await messages.cancel();
      await socket.close();
    });
    Future<Map<String, dynamic>> nextMsg() async {
      expect(
        await messages.moveNext().timeout(const Duration(seconds: 5)),
        isTrue,
      );
      return jsonDecode(messages.current as String) as Map<String, dynamic>;
    }

    // Remote WS must NOT increment server.connections.
    expect(server.connections, 0);

    final initial = await nextMsg();
    expect(initial['type'], 'state');
    expect(initial['presentationVersion'], 'v1');
    expect(initial['slideIndex'], 0);
    expect(initial['slideCount'], 2);
    expect(initial['stepIndex'], 0);
    expect(initial['stepCount'], 2);
    expect(initial['nextKind'], 'step');
    expect(initial['nextLabel'], 'Próxima etapa');
    expect(initial['nextTitle'], 'Slide Um');
    expect(initial['preview'], 'v1:0:0');
    expect(initial['nextPreview'], 'v1:0:1');
    expect(initial['laserColor'], '#B9F254');
    expect(initial['appearance'], 'indigoCyan');
    expect(initial['projectionQrAvailable'], isTrue);
    expect(initial['projectionQrVisible'], isFalse);
    expect(initial['slides'], [
      {'index': 0, 'title': 'Slide Um', 'steps': 2},
      {'index': 1, 'title': 'Slide Dois', 'steps': 1},
    ]);

    // Local mode broadcasts.
    repo.next();
    final afterStep = await nextMsg();
    expect(afterStep['stepIndex'], 1);
    expect(afterStep['nextKind'], 'slide');
    expect(afterStep['nextLabel'], 'Slide 2');
    expect(afterStep['nextTitle'], 'Slide Dois');
    expect(afterStep['nextPreview'], 'v1:1:0');

    appearance.value = AppearanceTheme.graphiteLime;
    final afterTheme = await nextMsg();
    expect(afterTheme['appearance'], 'graphiteLime');

    // Transition to presenting mode and advance to end.
    repo.shareCurrentPosition();
    repo.next();
    final atEnd = await nextMsg();
    expect(atEnd['slideIndex'], 1);
    expect(atEnd['stepIndex'], 0);
    expect(atEnd['nextKind'], 'end');
    expect(atEnd['nextLabel'], isNull);
    expect(atEnd['nextTitle'], isNull);
    expect(atEnd['nextPreview'], isNull);
    expect(atEnd['next'], isFalse);
    expect(atEnd['previous'], isTrue);

    // Black mode clears preview but preserves nextPreview & nextTitle.
    repo.previous();
    await nextMsg();
    repo.toggleBlack();
    final blackState = await nextMsg();
    expect(blackState['black'], isTrue);
    expect(blackState['preview'], isNull);
    expect(blackState['nextPreview'], 'v1:1:0');
    expect(blackState['nextTitle'], 'Slide Dois');

    // Whiteboard clears nextPreview/nextTitle and sets nextKind to end.
    repo.toggleBlack();
    await nextMsg();
    repo.toggleWhiteboard();
    final wbState = await nextMsg();
    expect(wbState['whiteboard'], isTrue);
    expect(wbState['preview'], isNull);
    expect(wbState['nextPreview'], isNull);
    expect(wbState['nextTitle'], isNull);
    expect(wbState['nextKind'], 'end');
  });

  test('remote ws closes with 4401 on regenerateRemoteToken, disableRemote, and repo.end; goingAway on stop', () async {
    final deck = const Presentation(
      version: 'vclose',
      title: 'Fechamento',
      directory: '',
      slides: [
        Slide(fileName: 'a.png', path: '', width: 1, height: 1, title: 'Um'),
      ],
    );
    final repo = PresentationRepositoryImpl(FixtureImporter(deck));
    final server = LanServerService(
      repo,
      loadViewer: () async => {'flutter_bootstrap.js': Uint8List(0)},
    );
    addTearDown(() async {
      await server.stop();
      server.dispose();
      await repo.close();
    });

    await repo.loadDemo((_) {}, presentLocally: true);
    await server.start(preferredPort: 0);
    server.enableRemote();

    Future<int?> connectAndWaitClose(void Function() trigger) async {
      final socket = await WebSocket.connect(
        'ws://127.0.0.1:${server.port}/remote/ws?token=${server.remoteToken}',
      );
      final done = Completer<int?>();
      socket.listen(
        (_) {},
        onDone: () {
          if (!done.isCompleted) done.complete(socket.closeCode);
        },
        onError: (_) {
          if (!done.isCompleted) done.complete(socket.closeCode);
        },
      );
      // Set active remote laser to verify it gets cleared on 4401.
      socket.add(jsonEncode({'action': 'laser', 'x': 0.5, 'y': 0.5}));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(repo.laser.value, isNotNull);
      trigger();
      return done.future.timeout(const Duration(seconds: 5));
    }

    expect(await connectAndWaitClose(server.regenerateRemoteToken), 4401);
    expect(repo.laser.value, isNull);

    expect(await connectAndWaitClose(server.disableRemote), 4401);
    expect(repo.laser.value, isNull);

    server.enableRemote();
    expect(await connectAndWaitClose(repo.end), 4401);
    expect(repo.laser.value, isNull);

    repo.start();
    server.enableRemote();
    final socket = await WebSocket.connect(
      'ws://127.0.0.1:${server.port}/remote/ws?token=${server.remoteToken}',
    );
    final done = Completer<int?>();
    socket.listen(
      (_) {},
      onDone: () {
        if (!done.isCompleted) done.complete(socket.closeCode);
      },
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await server.stop();
    expect(
      await done.future.timeout(const Duration(seconds: 5)),
      WebSocketStatus.goingAway,
    );
  });

  test('remote next-preview and thumb endpoints serve expected frames and validate parameters', () async {
    final dir = await Directory.systemTemp.createTemp('remote_media_');
    final f00 = await File('${dir.path}/0_0.png').writeAsBytes([1]);
    final f01 = await File('${dir.path}/0_1.png').writeAsBytes([2, 2]);
    final f10 = await File('${dir.path}/1_0.png').writeAsBytes([3, 3, 3]);
    final prep = PagePreparation(null);
    final deck = Presentation(
      version: 'media1',
      title: 'Media',
      directory: dir.path,
      slides: [
        Slide.withFrames(
          title: 'Um',
          frames: [
            SlideFrame(
              fileName: '0_0.png',
              path: f00.path,
              width: 1,
              height: 1,
            ),
            SlideFrame(
              fileName: '0_1.png',
              path: f01.path,
              width: 1,
              height: 1,
              preparation: prep,
            ),
          ],
        ),
        Slide.withFrames(
          title: 'Dois',
          frames: [
            SlideFrame(
              fileName: '1_0.png',
              path: f10.path,
              width: 1,
              height: 1,
            ),
          ],
        ),
      ],
    );
    final repo = PresentationRepositoryImpl(FixtureImporter(deck));
    final server = LanServerService(
      repo,
      loadViewer: () async => {'flutter_bootstrap.js': Uint8List(0)},
    );
    final client = HttpClient();
    addTearDown(() async {
      client.close(force: true);
      await server.stop();
      server.dispose();
      await repo.close();
      await dir.delete(recursive: true);
    });

    await repo.loadDemo((_) {}, presentLocally: true);
    await server.start(preferredPort: 0);
    server.enableRemote();
    final token = server.remoteToken!;
    final origin = 'http://127.0.0.1:${server.port}';

    Future<(int, List<int>, String?)> get(String path) async {
      final req = await client.getUrl(Uri.parse('$origin$path'));
      final res = await req.close();
      final bytes = await res.fold<List<int>>([], (a, b) => a..addAll(b));
      return (res.statusCode, bytes, res.headers.value('Cache-Control'));
    }

    // Unauthorized requests.
    expect((await get('/remote/next-preview?frame=media1:0:1')).$1, 401);
    expect((await get('/remote/thumb?version=media1&slide=0')).$1, 401);

    // Next preview awaits preparation.
    final pendingNext = get(
      '/remote/next-preview?token=$token&frame=media1:0:1',
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    prep.finish(true);
    final nextStep = await pendingNext;
    expect(nextStep.$1, 200);
    expect(nextStep.$2, [2, 2]);

    // Stale frames return 404.
    expect(
      (await get('/remote/next-preview?token=$token&frame=media1:0:0')).$1,
      404,
    );
    expect(
      (await get('/remote/next-preview?token=$token&frame=media1:1:0')).$1,
      404,
    );

    // Thumb serves frames.last with Cache-Control: private, max-age=300.
    final thumb0 = await get(
      '/remote/thumb?token=$token&version=media1&slide=0',
    );
    expect(thumb0.$1, 200);
    expect(thumb0.$2, [2, 2]);
    expect(thumb0.$3, 'private, max-age=300');

    final thumb1 = await get(
      '/remote/thumb?token=$token&version=media1&slide=1',
    );
    expect(thumb1.$1, 200);
    expect(thumb1.$2, [3, 3, 3]);

    // Invalid thumb queries return 404.
    expect(
      (await get('/remote/thumb?token=$token&version=other&slide=0')).$1,
      404,
    );
    expect(
      (await get('/remote/thumb?token=$token&version=media1&slide=-1')).$1,
      404,
    );
    expect(
      (await get('/remote/thumb?token=$token&version=media1&slide=2')).$1,
      404,
    );
    expect(
      (await get('/remote/thumb?token=$token&version=media1&slide=abc')).$1,
      404,
    );

    // Advance to step 1 -> next-preview is slide 1 step 0, even during black mode.
    repo.next();
    repo.toggleBlack();
    final nextSlideWhileBlack = await get(
      '/remote/next-preview?token=$token&frame=media1:1:0',
    );
    expect(nextSlideWhileBlack.$1, 200);
    expect(nextSlideWhileBlack.$2, [3, 3, 3]);
    repo.toggleBlack();

    // Whiteboard makes next-preview unavailable (404).
    repo.toggleWhiteboard();
    expect(
      (await get('/remote/next-preview?token=$token&frame=media1:1:0')).$1,
      404,
    );
    repo.toggleWhiteboard();

    // Missing file on disk returns 503.
    await f10.delete();
    expect(
      (await get('/remote/next-preview?token=$token&frame=media1:1:0')).$1,
      503,
    );

    // Last slide has no next-preview -> 404.
    repo.next();
    expect(
      (await get('/remote/next-preview?token=$token&frame=media1:1:0')).$1,
      404,
    );
  });

  test('remote commands support goToSlide, projectionQr, optional black, and laser with disconnect cleanup', () async {
    final deck = const Presentation(
      version: 'cmd1',
      title: 'Comandos',
      directory: '',
      slides: [
        Slide(fileName: '0.png', path: '', width: 1, height: 1, title: 'Um'),
        Slide(fileName: '1.png', path: '', width: 1, height: 1, title: 'Dois'),
        Slide(fileName: '2.png', path: '', width: 1, height: 1, title: 'Tres'),
      ],
    );
    var qrAvailable = true;
    var qrVisible = false;
    const customLaser = (
      shape: LaserShape.arrow,
      color: LaserColor.blue,
      size: LaserSize.large,
    );
    final repo = PresentationRepositoryImpl(FixtureImporter(deck));
    final server = LanServerService(
      repo,
      loadViewer: () async => {'flutter_bootstrap.js': Uint8List(0)},
      projectionQrState: () => (available: qrAvailable, visible: qrVisible),
      onToggleProjectionQr: () => qrVisible = !qrVisible,
      laserAppearance: () => customLaser,
    );
    final client = HttpClient();
    addTearDown(() async {
      client.close(force: true);
      await server.stop();
      server.dispose();
      await repo.close();
    });

    await repo.loadDemo((_) {}, presentLocally: true);
    await server.start(preferredPort: 0);
    server.enableRemote();
    final token = server.remoteToken!;
    final origin = 'http://127.0.0.1:${server.port}';

    Future<(int, Map<String, dynamic>?)> postCmd(Object body) async {
      final req = await client.postUrl(Uri.parse('$origin/remote/command'));
      req.headers.set('X-Remote-Token', token);
      req.write(body is String ? body : jsonEncode(body));
      final res = await req.close();
      final text = await utf8.decoder.bind(res).join();
      return (
        res.statusCode,
        text.isEmpty ? null : jsonDecode(text) as Map<String, dynamic>,
      );
    }

    // goToSlide validation + execution.
    expect((await postCmd({'action': 'goToSlide', 'value': -1})).$1, 400);
    expect((await postCmd({'action': 'goToSlide', 'value': 3})).$1, 400);
    expect((await postCmd({'action': 'goToSlide', 'value': '1'})).$1, 400);
    expect((await postCmd({'action': 'goToSlide', 'value': 1.5})).$1, 400);
    final jumped = await postCmd({'action': 'goToSlide', 'value': 2});
    expect(jumped.$1, 200);
    expect(jumped.$2!['slideIndex'], 2);
    expect(repo.snapshot.slideIndex, 2);

    // black optional value.
    expect((await postCmd({'action': 'black', 'value': 'no'})).$1, 400);
    expect((await postCmd({'action': 'black'})).$2!['black'], isTrue);
    expect((await postCmd({'action': 'black'})).$2!['black'], isFalse);

    // Connect WS to observe pushes and test WS commands + laser ownership.
    final ws1 = await WebSocket.connect(
      'ws://127.0.0.1:${server.port}/remote/ws?token=$token',
    );
    final it1 = StreamIterator<dynamic>(ws1);
    addTearDown(() async {
      await it1.cancel();
      await ws1.close();
    });
    await it1.moveNext(); // initial state

    // Malformed and >512 byte WS messages must be ignored safely.
    ws1.add('{not-json');
    ws1.add(jsonEncode({'action': 'next', 'pad': 'x' * 520}));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(repo.snapshot.slideIndex, 2);

    // goToSlide over WS.
    ws1.add(jsonEncode({'action': 'goToSlide', 'value': 0}));
    expect(await it1.moveNext().timeout(const Duration(seconds: 5)), isTrue);
    expect(jsonDecode(it1.current as String)['slideIndex'], 0);

    // projectionQr over WS and HTTP.
    expect((await postCmd({'action': 'projectionQr', 'value': 1})).$1, 400);
    ws1.add(jsonEncode({'action': 'projectionQr'}));
    expect(await it1.moveNext().timeout(const Duration(seconds: 5)), isTrue);
    final qrOn = jsonDecode(it1.current as String) as Map<String, dynamic>;
    expect(qrOn['projectionQrVisible'], isTrue);
    expect(qrVisible, isTrue);

    // Idempotent value:true does not toggle off.
    await postCmd({'action': 'projectionQr', 'value': true});
    expect(qrVisible, isTrue);
    await postCmd({'action': 'projectionQr', 'value': false});
    expect(await it1.moveNext().timeout(const Duration(seconds: 5)), isTrue);
    expect(jsonDecode(it1.current as String)['projectionQrVisible'], isFalse);

    // When unavailable, projectionQr is a no-op.
    qrAvailable = false;
    await postCmd({'action': 'projectionQr'});
    expect(qrVisible, isFalse);

    // Laser over HTTP: validation + move + clear.
    expect((await postCmd({'action': 'laser', 'x': -0.1, 'y': 0.5})).$1, 400);
    expect((await postCmd({'action': 'laser', 'x': 0.5, 'y': 1.1})).$1, 400);
    expect((await postCmd({'action': 'laser', 'x': 0.5, 'y': null})).$1, 400);
    expect(
      (await postCmd({'action': 'laser', 'x': 0.5, 'y': 0.5, 'tracing': 'bad'}))
          .$1,
      400,
    );
    expect((await postCmd({'action': 'laser', 'x': 0.4, 'y': 0.6})).$1, 200);
    expect(repo.laser.value?.x, 0.4);
    expect(repo.laser.value?.y, 0.6);
    expect(repo.laser.value?.appearance, customLaser);
    expect((await postCmd({'action': 'laser', 'active': false})).$1, 200);
    expect(repo.laser.value, isNull);

    // Laser over WS with tracing + auto-clear when owning WS disconnects.
    ws1.add(
      jsonEncode({'action': 'laser', 'x': 0.25, 'y': 0.75, 'tracing': true}),
    );
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(repo.laser.value?.x, 0.25);
    expect(repo.laser.value?.y, 0.75);
    expect(repo.laser.value?.stroke, isNotNull);
    expect(repo.laser.value?.appearance, customLaser);

    // Clear on x:null, y:null.
    ws1.add(jsonEncode({'action': 'laser', 'x': null, 'y': null}));
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(repo.laser.value, isNull);

    // Re-acquire laser ownership on ws1, then disconnect ws1 -> clears laser.
    ws1.add(jsonEncode({'action': 'laser', 'x': 0.3, 'y': 0.3}));
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(repo.laser.value, isNotNull);
    await it1.cancel();
    await ws1.close();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(repo.laser.value, isNull);

    // If server clears laser (repo.setLaser(null)), disconnecting the old WS
    // must NOT clobber a newer local/desktop laser.
    final ws2 = await WebSocket.connect(
      'ws://127.0.0.1:${server.port}/remote/ws?token=$token',
    );
    ws2.add(jsonEncode({'action': 'laser', 'x': 0.8, 'y': 0.2}));
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(repo.laser.value?.x, 0.8);
    repo.setLaser(null);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    repo.setLaser((x: 0.1, y: 0.1));
    await ws2.close();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(repo.laser.value?.x, 0.1);
    expect(repo.laser.value?.y, 0.1);
  });

  test('PresenterViewModel binds remote callbacks on SharingRepositoryImpl and pushes QR & laser updates', () async {
    final deck = const Presentation(
      version: 'vm1',
      title: 'ViewModel',
      directory: '',
      slides: [
        Slide(fileName: '0.png', path: '', width: 1, height: 1, title: 'Um'),
      ],
    );
    final repo = PresentationRepositoryImpl(FixtureImporter(deck));
    final server = LanServerService(
      repo,
      loadViewer: () async => {'flutter_bootstrap.js': Uint8List(0)},
    );
    final sharing = SharingRepositoryImpl(server, _FakeNetworkService());
    final projection = _FakeProjectionRepository();
    final laserPrefs = _FakeLaserPreferences();
    final vm = PresenterViewModel(
      repo,
      sharing,
      projection,
      laserPreferences: laserPrefs,
    );
    addTearDown(() async {
      await vm.shutdown();
      projection.dispose();
    });

    await server.start(preferredPort: 0);
    await vm.demo();
    await vm.enableRemote();
    await vm.openForAudience();

    final socket = await WebSocket.connect(
      'ws://127.0.0.1:${server.port}/remote/ws?token=${vm.remoteToken}',
    );
    final messages = StreamIterator<dynamic>(socket);
    addTearDown(() async {
      await messages.cancel();
      await socket.close();
    });

    expect(await messages.moveNext(), isTrue);
    final initial =
        jsonDecode(messages.current as String) as Map<String, dynamic>;
    expect(initial['projectionQrAvailable'], isTrue);
    expect(initial['projectionQrVisible'], isTrue);
    expect(vm.projectionInvitationMode, ProjectionInvitationMode.fullscreen);
    expect(initial['laserColor'], '#F32F45');

    socket.add(jsonEncode({'action': 'projectionQr'}));
    expect(
      await messages.moveNext().timeout(const Duration(seconds: 5)),
      isTrue,
    );
    final afterQrOff =
        jsonDecode(messages.current as String) as Map<String, dynamic>;
    expect(afterQrOff['projectionQrVisible'], isFalse);
    expect(vm.projectionInvitationVisible, isFalse);

    socket.add(jsonEncode({'action': 'projectionQr'}));
    expect(
      await messages.moveNext().timeout(const Duration(seconds: 5)),
      isTrue,
    );
    final afterQr =
        jsonDecode(messages.current as String) as Map<String, dynamic>;
    expect(afterQr['projectionQrVisible'], isTrue);
    expect(vm.projectionInvitationVisible, isTrue);

    await vm.saveLaserSettings(
      const LaserSettings(
        appearance: (
          shape: LaserShape.dot,
          color: LaserColor.blue,
          size: LaserSize.normal,
        ),
      ),
    );
    expect(
      await messages.moveNext().timeout(const Duration(seconds: 5)),
      isTrue,
    );
    final afterLaser =
        jsonDecode(messages.current as String) as Map<String, dynamic>;
    expect(afterLaser['laserColor'], '#65CCFF');

    vm.lessonClock.setGoal(const Duration(minutes: 30));
    expect(
      await messages.moveNext().timeout(const Duration(seconds: 5)),
      isTrue,
    );
    final withGoal = jsonDecode(messages.current as String) as Map;
    expect(withGoal['stopwatch']['goalMinutes'], 30);
    expect(withGoal['stopwatch']['startedAtMs'], isA<int>());
    expect(withGoal['stopwatch']['accumulatedMs'], 0);
    socket.add(jsonEncode({'action': 'stopwatchRunning', 'value': false}));
    expect(
      await messages.moveNext().timeout(const Duration(seconds: 5)),
      isTrue,
    );
    final paused = jsonDecode(messages.current as String) as Map;
    expect(paused['stopwatch']['running'], isFalse);
    expect(paused['stopwatch']['startedAtMs'], isNull);
    expect(
      paused['stopwatch']['accumulatedMs'],
      paused['stopwatch']['elapsedMs'],
    );
    expect(vm.lessonClock.running, isFalse);

    socket.add(jsonEncode({'action': 'stopwatchRunning', 'value': true}));
    expect(
      await messages.moveNext().timeout(const Duration(seconds: 5)),
      isTrue,
    );
    final resumed =
        (jsonDecode(messages.current as String) as Map)['stopwatch'];
    expect(resumed['startedAtMs'], isA<int>());
    expect(resumed['accumulatedMs'], paused['stopwatch']['accumulatedMs']);

    socket.add(jsonEncode({'action': 'stopwatchReset'}));
    expect(
      await messages.moveNext().timeout(const Duration(seconds: 5)),
      isTrue,
    );
    final reset = (jsonDecode(messages.current as String) as Map)['stopwatch'];
    expect(reset['startedAtMs'], isA<int>());
    expect(reset['accumulatedMs'], 0);
    expect(reset['goalMinutes'], 30);
  });

  test('slides ?thumb=1 downscales wide images, caches, sets distinct ETag, supports 304/HEAD and enforces allowsFrame', () async {
    final dir = await Directory.systemTemp.createTemp('thumb_server_');
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      const ui.Rect.fromLTWH(0, 0, 640, 360),
      ui.Paint()..color = const ui.Color(0xFF123456),
    );
    final picture = recorder.endRecording();
    final wideImage = await picture.toImage(640, 360);
    final pngBytes = (await wideImage.toByteData(
      format: ui.ImageByteFormat.png,
    ))!.buffer.asUint8List();
    wideImage.dispose();
    picture.dispose();

    final wideFile = await File('${dir.path}/wide.png').writeAsBytes(pngBytes);
    final dummyFile = await File('${dir.path}/dummy.png')
        .writeAsBytes([1, 2, 3, 4]);
    final deck = Presentation(
      version: 'thumb1',
      title: 'Thumb',
      directory: dir.path,
      slides: [
        Slide(
          fileName: 'wide.png',
          path: wideFile.path,
          width: 640,
          height: 360,
          title: 'Wide',
        ),
        Slide(
          fileName: 'dummy.png',
          path: dummyFile.path,
          width: 640,
          height: 360,
          title: 'Dummy',
        ),
      ],
    );
    final repo = PresentationRepositoryImpl(FixtureImporter(deck));
    final server = LanServerService(
      repo,
      loadViewer: () async => {'flutter_bootstrap.js': Uint8List(0)},
    );
    final client = HttpClient();
    addTearDown(() async {
      client.close(force: true);
      await server.stop();
      server.dispose();
      await repo.close();
      await dir.delete(recursive: true);
    });

    await repo.loadDemo((_) {});
    await server.start(preferredPort: 0);
    final origin = 'http://127.0.0.1:${server.port}';

    Future<HttpClientResponse> getSlide(
      String name, {
      bool thumb = false,
      String method = 'GET',
      String? etag,
    }) async {
      final req = await client.openUrl(
        method,
        Uri.parse('$origin/slides/thumb1/$name${thumb ? '?thumb=1' : ''}'),
      );
      if (etag != null) {
        req.headers.set(HttpHeaders.ifNoneMatchHeader, etag);
      }
      return req.close();
    }

    // Not started -> 404 even for ?thumb=1.
    final blocked = await getSlide('wide.png', thumb: true);
    expect(blocked.statusCode, 404);
    await blocked.drain<void>();

    repo.start();
    final fullRes = await getSlide('wide.png');
    expect(fullRes.statusCode, 200);
    final fullEtag = fullRes.headers.value('ETag')!;
    final fullBody = await fullRes.fold<List<int>>([], (a, b) => a..addAll(b));
    expect(fullBody, pngBytes);

    final thumbRes = await getSlide('wide.png', thumb: true);
    expect(thumbRes.statusCode, 200);
    expect(thumbRes.headers.value('Cache-Control'), 'private, no-cache');
    final thumbEtag = thumbRes.headers.value('ETag')!;
    expect(thumbEtag, isNot(fullEtag));
    final thumbBody = Uint8List.fromList(
      await thumbRes.fold<List<int>>([], (a, b) => a..addAll(b)),
    );
    final thumbCodec = await ui.instantiateImageCodec(thumbBody);
    final thumbFrame = await thumbCodec.getNextFrame();
    expect(thumbFrame.image.width, 320);
    expect(thumbFrame.image.height, 180);
    thumbFrame.image.dispose();
    thumbCodec.dispose();

    // Cached & 304/HEAD support.
    for (final method in ['GET', 'HEAD']) {
      final notModified = await getSlide(
        'wide.png',
        thumb: true,
        method: method,
        etag: thumbEtag,
      );
      expect(notModified.statusCode, 304);
      await notModified.drain<void>();
    }
    final headThumb = await getSlide('wide.png', thumb: true, method: 'HEAD');
    expect(headThumb.statusCode, 200);
    expect(headThumb.contentLength, thumbBody.length);
    await headThumb.drain<void>();

    // Dummy invalid image bytes fall back gracefully to original bytes.
    final dummyThumb = await getSlide('dummy.png', thumb: true);
    expect(dummyThumb.statusCode, 200);
    expect(await dummyThumb.fold<List<int>>([], (a, b) => a..addAll(b)), [
      1,
      2,
      3,
      4,
    ]);
  });

  test('LAN server maps logical slide annotations across steps and whiteboard pages', () async {
    final deck = Presentation(
      version: 'ann1',
      title: 'Anotacoes',
      directory: '',
      slides: [
        Slide.withFrames(
          title: 'Stepped',
          frames: const [
            SlideFrame(fileName: 's0.png', path: '', width: 100, height: 100),
            SlideFrame(fileName: 's1.png', path: '', width: 100, height: 100),
          ],
        ),
      ],
    );
    final repo = PresentationRepositoryImpl(FixtureImporter(deck));
    final server = LanServerService(
      repo,
      loadViewer: () async => {'flutter_bootstrap.js': Uint8List(0)},
    );
    final client = HttpClient();
    addTearDown(() async {
      client.close(force: true);
      await server.stop();
      server.dispose();
      await repo.close();
    });
    await repo.loadDemo((_) {});
    repo.start();
    await server.start(preferredPort: 0);

    final socket = await WebSocket.connect(
      'ws://127.0.0.1:${server.port}/ws?annotations=1',
    );
    final stream = StreamIterator<dynamic>(socket);
    addTearDown(() async {
      await stream.cancel();
      await socket.close();
    });
    await stream.moveNext(); // initial snapshot

    const mark = SlideAnnotation(AnnotationTool.line, [
      (x: 0.1, y: 0.1),
      (x: 0.8, y: 0.8),
    ]);
    repo.annotations.add(repo.snapshot.annotationFrame!, mark);
    expect(await stream.moveNext(), isTrue);
    final firstMsg =
        jsonDecode(stream.current as String) as Map<String, dynamic>;
    expect(firstMsg['type'], 'annotations');
    expect(firstMsg['url'], '/slides/ann1/s0.png');

    // Advance to step 1 while keepAnnotationsAcrossSteps is true (default).
    repo.next();
    expect(await stream.moveNext(), isTrue);
    final step1Snapshot =
        jsonDecode(stream.current as String) as Map<String, dynamic>;
    expect(
      (step1Snapshot['annotations'] as Map)['/slides/ann1/s1.png'],
      hasLength(1),
    );

    // Adding a mark on step 1 broadcasts for s1.png (and in review mode both s0 and s1).
    repo.setNavigation(AudienceNavigation.review);
    await stream.moveNext();
    const secondMark = SlideAnnotation(AnnotationTool.line, [
      (x: 0.2, y: 0.2),
      (x: 0.5, y: 0.5),
    ]);
    repo.annotations.add(repo.snapshot.annotationFrame!, secondMark);
    final receivedUrls = <String>{};
    for (var i = 0; i < 2; i++) {
      expect(await stream.moveNext(), isTrue);
      final msg = jsonDecode(stream.current as String) as Map<String, dynamic>;
      expect(msg['type'], 'annotations');
      receivedUrls.add(msg['url'] as String);
    }
    expect(receivedUrls, {'/slides/ann1/s0.png', '/slides/ann1/s1.png'});

    // Disabling keepAnnotationsAcrossSteps isolates annotations per step.
    repo.setKeepAnnotationsAcrossSteps(false);
    await stream.moveNext();
    expect(repo.snapshot.annotationFrame, 's1.png');

    // Whiteboard page & background propagation + annotation broadcast.
    repo.toggleWhiteboard();
    await stream.moveNext();
    repo.setWhiteboardBackground(WhiteboardBackground.lined);
    await stream.moveNext();
    repo.addWhiteboardPage();
    expect(await stream.moveNext(), isTrue);
    final wbSnapshot =
        jsonDecode(stream.current as String) as Map<String, dynamic>;
    expect(wbSnapshot['whiteboardPage'], 1);
    expect(wbSnapshot['whiteboardBackground'], 'lined');
    final decodedWb = AudienceSnapshotDecoder.decode(wbSnapshot);
    expect(decodedWb.whiteboardPage, 1);
    expect(decodedWb.whiteboardBackground, WhiteboardBackground.lined);

    repo.annotations.add(repo.snapshot.annotationFrame!, mark);
    expect(await stream.moveNext(), isTrue);
    final wbAnn = jsonDecode(stream.current as String) as Map<String, dynamic>;
    expect(wbAnn['url'], whiteboardFrameFor(1));
  });

  testWidgets(
    'ViewerRepositoryImpl accepts whiteboard page frames and ViewerSlideImage renders background and page annotations',
    (tester) async {
      final connection = _FakeViewerConnection();
      final viewerRepo = ViewerRepositoryImpl(connection);
      addTearDown(viewerRepo.dispose);

      connection.pushSnapshot({
        'protocolVersion': 1,
        'instance': 'inst1',
        'revision': 5,
        'status': 'presenting',
        'isBlack': false,
        'isWhiteboard': true,
        'whiteboardPage': 2,
        'whiteboardBackground': 'grid',
        'slideIndex': 0,
        'stepIndex': 0,
        'presentation': {
          'version': 'v1',
          'title': 'Aula',
          'slideCount': 1,
          'slides': [
            {
              'index': 0,
              'title': 'Um',
              'url': '/slides/v1/0.png',
              'width': 100,
              'height': 100,
            },
          ],
        },
      });
      connection.pushAnnotations({
        'instance': 'inst1',
        'revision': 5,
        'url': whiteboardFrameFor(2),
        'marks': [
          const SlideAnnotation(AnnotationTool.line, [
            (x: 0.1, y: 0.1),
            (x: 0.9, y: 0.9),
          ]).toJson(),
        ],
      });
      expect(viewerRepo.annotations.value[whiteboardFrameFor(2)], hasLength(1));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ViewerSlideImage(
              snapshot: viewerRepo.snapshot!,
              laser: viewerRepo.laser,
              annotations: viewerRepo.annotations,
              showLaser: false,
            ),
          ),
        ),
      );
      expect(find.byType(Whiteboard), findsOneWidget);
      expect(
        tester.widget<Whiteboard>(find.byType(Whiteboard)).background,
        WhiteboardBackground.grid,
      );
    },
  );
}

class _FakeViewerConnection extends ViewerConnectionService {
  _FakeViewerConnection() : super(Uri.parse('http://127.0.0.1:8080/'));

  bool _connected = false;
  Map<String, dynamic>? _message;

  @override
  bool get connected => _connected;

  @override
  Map<String, dynamic>? get message => _message;

  void pushSnapshot(Map<String, dynamic> data) {
    _connected = true;
    _message = data;
    notifyListeners();
  }

  void pushAnnotations(Map<String, dynamic> data) {
    onAnnotations?.call(data);
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../repositories/presentation/presentation_repository.dart';
import '../../../core/exceptions/app_exception.dart';
import '../../../domain/entities/laser.dart';
import '../../../domain/entities/classroom_tools.dart';
import '../../../domain/entities/slide_annotation.dart' show whiteboardFrameFor;
import '../../../domain/entities/audience_protocol.dart';
import '../../../domain/entities/appearance_theme.dart';
import 'audience_snapshot_message.dart';
import '../../../domain/entities/presentation.dart';
import '../import/wifi_slide_image.dart'
    show
        ensureWifiSlideVariantFromPngFile,
        wifiImageThreshold,
        wifiSlideVariant;

class LanServerService extends ChangeNotifier {
  LanServerService(
    this._presentation, {
    this.loadViewer,
    this.appearance,
    this.loadRemoteHtml,
    this.projectionQrState,
    this.onToggleProjectionQr,
    this.laserAppearance,
  });
  final PresentationRepository _presentation;
  final Future<Map<String, Uint8List>> Function()? loadViewer;
  final ValueListenable<AppearanceTheme>? appearance;
  final Future<String> Function()? loadRemoteHtml;
  ({bool available, bool visible}) Function()? projectionQrState;
  VoidCallback? onToggleProjectionQr;
  LaserAppearance Function()? laserAppearance;
  AppearanceTheme get _theme => appearance?.value ?? AppearanceTheme.standard;
  HttpServer? _server;
  bool _remoteEnabled = false;
  bool get remoteEnabled => _remoteEnabled;
  String? _remoteToken;
  String? get remoteToken => _remoteToken;

  static String _generateToken() {
    final random = Random.secure();
    const chars =
        '0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';
    return List.generate(24, (_) => chars[random.nextInt(chars.length)]).join();
  }

  void enableRemote() {
    if (!_presentation.snapshot.status.isActive) return;
    _remoteEnabled = true;
    _remoteToken ??= _generateToken();
    notifyListeners();
  }

  void regenerateRemoteToken() {
    if (!_remoteEnabled) return;
    _remoteToken = _generateToken();
    _closeRemoteClients(4401, 'Sessão encerrada ou código renovado');
    notifyListeners();
  }

  void disableRemote() {
    _remoteEnabled = false;
    _remoteToken = null;
    _closeRemoteClients(4401, 'Sessão encerrada ou código renovado');
    notifyListeners();
  }

  void notifyRemoteStateChanged() => _publishRemote();

  bool _isValidRemoteToken(HttpRequest request) {
    if (!_remoteEnabled || _remoteToken == null) return false;
    final header = request.headers.value('x-remote-token');
    final query = request.uri.queryParameters['token'];
    final candidate = (header != null && header.isNotEmpty) ? header : query;
    return candidate != null && candidate == _remoteToken;
  }

  Map<String, Object?> _remoteState() {
    final snapshot = _presentation.snapshot;
    final deck = snapshot.presentation;
    final nextPos = snapshot.nextPosition;
    final nextLabel = nextPos == null
        ? null
        : nextPos.slideIndex == snapshot.slideIndex
        ? 'Próxima etapa'
        : 'Slide ${nextPos.slideIndex + 1}';
    final nextKind = nextPos == null
        ? 'end'
        : nextPos.slideIndex == snapshot.slideIndex
        ? 'step'
        : 'slide';
    final qr = projectionQrState?.call() ?? (available: false, visible: false);
    final laserColorArgb =
        (laserAppearance?.call() ?? defaultLaserAppearance).color.argb;
    final laserColorHex =
        '#${(laserColorArgb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
    return {
      'type': 'state',
      'position': snapshot.positionLabel,
      'title': deck?.title ?? '',
      'notes': snapshot.currentSlide?.notes ?? '',
      'presentationVersion': deck?.version,
      'slideIndex': snapshot.slideIndex,
      'slideCount': deck?.slides.length ?? 0,
      'stepIndex': snapshot.stepIndex,
      'stepCount': snapshot.currentSlide?.frames.length ?? 0,
      'nextLabel': nextLabel,
      'nextTitle': nextPos == null || snapshot.isWhiteboard || deck == null
          ? null
          : deck.slides[nextPos.slideIndex].title,
      'nextKind': nextKind,
      'appearance': _theme.name,
      'laserColor': laserColorHex,
      'preview':
          snapshot.isBlack ||
              snapshot.isWhiteboard ||
              snapshot.currentFrame == null ||
              deck == null
          ? null
          : '${deck.version}:${snapshot.slideIndex}:${snapshot.stepIndex}',
      'nextPreview': nextPos == null || snapshot.isWhiteboard || deck == null
          ? null
          : '${deck.version}:${nextPos.slideIndex}:${nextPos.stepIndex}',
      'black': snapshot.isBlack,
      'whiteboard': snapshot.isWhiteboard,
      'whiteboardPage': snapshot.whiteboardPage,
      'whiteboardPageCount': snapshot.whiteboardPageCount,
      'timer': _presentation.classroom.timer?.toJson(),
      'stopwatch': _presentation.classroom.lessonClock.toJson(),
      'poll': _presentation.classroom.poll?.toJson(),
      'previous': snapshot.previousPosition != null,
      'next': nextPos != null,
      'projectionQrAvailable': qr.available,
      'projectionQrVisible': qr.visible,
      'slides': [
        if (deck != null)
          for (var i = 0; i < deck.slides.length; i++)
            if (!deck.slides[i].hidden)
              {
                'index': i,
                'title': deck.slides[i].title,
                'steps': deck.slides[i].frames.length,
              },
      ],
    };
  }

  final Map<WebSocket, bool> _clients = {};
  final _annotationClients = <WebSocket>{};
  final _remoteClients = <WebSocket>{};
  WebSocket? _remoteLaserOwner;
  String? _lastRemotePayload;
  Map<String, Uint8List> _viewer = {};
  final Map<String, ({Uint8List bytes, String mime})> _thumbCache = {};
  final _pendingThumbnails =
      <String, Future<({Uint8List bytes, String mime})>>{};
  String? _thumbCacheVersion;
  final _pendingWifiVariants = <String, Future<File?>>{};
  final _nonWifiEligible = <String>{};
  String? _wifiVariantVersion;
  bool get isRunning => _server != null;
  int get port => _server?.port ?? 0;
  int get connections => _clients.length;

  Future<void> start({int preferredPort = 8080}) async {
    if (isRunning) return;
    if (loadViewer != null) {
      _viewer = await loadViewer!();
    } else {
      final bytes = await rootBundle.load('assets/viewer.zip');
      final archive = ZipDecoder().decodeBytes(bytes.buffer.asUint8List());
      _viewer = {
        for (final file in archive.files)
          if (file.isFile)
            file.name.replaceAll('\\', '/'): Uint8List.fromList(file.content),
      };
    }
    if (!_viewer.containsKey('flutter_bootstrap.js') &&
        !_viewer.containsKey('flutter_bootstrap.js.gz')) {
      throw const AppException(
        'O visualizador não está compilado. Execute scripts/build.ps1 antes de compartilhar.',
      );
    }
    for (var attempt = 0; attempt < 10; attempt++) {
      try {
        _server = await HttpServer.bind(
          InternetAddress.anyIPv4,
          preferredPort == 0 ? 0 : preferredPort + attempt,
        );
        break;
      } on SocketException {
        if (attempt == 9) rethrow;
      }
    }
    _presentation.addListener(_publish);
    _presentation.laser.addListener(_publishLaser);
    _presentation.annotations.addListener(_publishAnnotations);
    _presentation.classroom.addListener(_publishClassroom);
    _presentation.classroom.lessonClock.addListener(_publishRemote);
    appearance?.addListener(_publishAppearance);
    _server!.listen((request) => unawaited(_handle(request)));
    notifyListeners();
  }

  PresentationSnapshot? _lastPublished;

  void _publishAppearance() {
    _publishRemote();
    _broadcast(_encodeSnapshot(_presentation.audienceSnapshot));
  }

  void _publish() {
    final current = _presentation.snapshot;
    if (!current.status.isActive) {
      if (_remoteEnabled) {
        disableRemote();
      } else if (_remoteClients.isNotEmpty) {
        _closeRemoteClients(4401, 'Sessão encerrada ou código renovado');
      }
    } else {
      _publishRemote();
    }
    if (current.status == PresentationStatus.local && _clients.isNotEmpty) {
      for (final client in _clients.keys.toList()) {
        unawaited(
          client.close(WebSocketStatus.goingAway, 'Compartilhamento encerrado'),
        );
        _remove(client);
      }
    }
    final snapshot = _presentation.audienceSnapshot;
    if (identical(snapshot, _lastPublished)) return;
    _lastPublished = snapshot;
    _broadcast(_encodeSnapshot(snapshot));
  }

  Iterable<({String url, String key})> _allowedAnnotationTargets(
    PresentationSnapshot snapshot,
  ) sync* {
    final deck = snapshot.presentation;
    if (deck == null ||
        snapshot.status != PresentationStatus.presenting ||
        snapshot.isBlack ||
        _presentation.snapshot.presentation?.version != deck.version) {
      return;
    }
    if (snapshot.isWhiteboard) {
      final frame = whiteboardFrameFor(snapshot.whiteboardPage);
      yield (url: frame, key: frame);
      return;
    }
    for (var index = 0; index < deck.slides.length; index++) {
      for (final step in snapshot.audienceSteps(index)) {
        final frame = deck.slides[index].frames[step];
        final key = snapshot.annotationFrameFor(index, step);
        if (key != null) {
          yield (url: '/slides/${deck.version}/${frame.fileName}', key: key);
        }
      }
    }
  }

  Map<String, Object?> _encodeSnapshot(PresentationSnapshot snapshot) {
    final payload = AudienceSnapshotMessage.encode(snapshot);
    payload['appearance'] = _theme.name;
    if (snapshot.status == PresentationStatus.presenting) {
      payload['classroom'] = _presentation.classroom.snapshot.toJson();
    }
    final store = _presentation.annotations;
    final annotated = store.annotatedFrames.toSet();
    if (annotated.isEmpty) return payload;
    final allowed = _allowedAnnotationTargets(snapshot)
        .where((target) => annotated.contains(target.key))
        .toList();
    final marks = {
      for (final target in allowed)
        if (store.marks(target.key).isNotEmpty)
          target.url: store
              .marks(target.key)
              .map((mark) => mark.toJson())
              .toList(),
    };
    if (marks.isNotEmpty) payload['annotations'] = marks;
    final currentUrl = snapshot.isWhiteboard
        ? whiteboardFrameFor(snapshot.whiteboardPage)
        : snapshot.currentFrame == null
        ? null
        : '/slides/${snapshot.presentation!.version}/${snapshot.currentFrame!.fileName}';
    final draftTarget =
        allowed
            .where(
              (target) =>
                  target.url == currentUrl &&
                  store.previewFor(target.key) != null,
            )
            .firstOrNull ??
        allowed
            .where((target) => store.previewFor(target.key) != null)
            .firstOrNull;
    if (draftTarget != null) {
      if (store.previewFor(draftTarget.key) case final draft?) {
        payload['annotationDraft'] = {
          'url': draftTarget.url,
          'draft': draft.toJson(),
          'replaceIndex': ?store.replacementIndex,
        };
      }
    }
    return payload;
  }

  void _publishAnnotations() {
    final store = _presentation.annotations;
    final frame = store.changedFrame;
    final snapshot = _presentation.audienceSnapshot;
    if (_annotationClients.isEmpty || frame == null) return;
    final urls = _allowedAnnotationTargets(snapshot)
        .where((target) => target.key == frame)
        .map((target) => target.url)
        .toList();
    if (urls.isEmpty) return;
    for (final url in urls) {
      final message = jsonEncode({
        'protocolVersion': audienceProtocolVersion,
        'type': 'annotations',
        'instance': snapshot.instance,
        'revision': snapshot.revision,
        'url': url,
        if (store.changedPreview) ...{
          'draft': store.previewFor(frame)?.toJson(),
          'replaceIndex': ?store.replacementIndex,
        } else
          'marks': store.marks(frame).map((mark) => mark.toJson()).toList(),
      });
      for (final socket in _annotationClients.toList()) {
        try {
          socket.add(message);
        } catch (_) {
          _remove(socket);
        }
      }
    }
  }

  Map<String, Object?> _laserMessage() {
    final snapshot = _presentation.audienceSnapshot;
    return {
      'protocolVersion': audienceProtocolVersion,
      ...LaserUpdate(
        snapshot.instance,
        snapshot.revision,
        _presentation.laser.value,
      ).toJson(),
    };
  }

  void _publishLaser() {
    if (_presentation.laser.value == null) {
      _remoteLaserOwner = null;
    }
    if (_presentation.audienceSnapshot.status ==
            PresentationStatus.presenting &&
        _presentation.snapshot.status == PresentationStatus.presenting) {
      _broadcast(_laserMessage(), laserOnly: true);
    }
  }

  void _publishClassroom() {
    _publishRemote();
    final snapshot = _presentation.audienceSnapshot;
    if (snapshot.status == PresentationStatus.presenting &&
        _presentation.snapshot.status == PresentationStatus.presenting) {
      _broadcast({
        'protocolVersion': audienceProtocolVersion,
        'type': 'classroom',
        'instance': snapshot.instance,
        'classroom': _presentation.classroom.snapshot.toJson(),
      });
    }
  }

  void _handleViewerSocketMessage(Object? data) {
    if (data is! String ||
        data.length > 2048 ||
        utf8.encode(data).length > 2048) {
      return;
    }
    if (_presentation.audienceSnapshot.status !=
        PresentationStatus.presenting) {
      return;
    }
    try {
      final decoded = jsonDecode(data);
      if (decoded is! Map) return;
      final version = decoded['protocolVersion'];
      if (version != null &&
          (version is! int || version != audienceProtocolVersion)) {
        return;
      }
      switch (decoded['type']) {
        case 'poll_vote':
          final pollId = decoded['pollId'];
          final optionIndex = decoded['optionIndex'];
          final voterId = decoded['voterId'];
          if (pollId is! String || optionIndex is! int || voterId is! String) {
            return;
          }
          _presentation.classroom.recordVote(
            pollId: pollId,
            optionIndex: optionIndex,
            voterId: voterId,
          );
        case 'question_submit':
          final text = decoded['text'];
          final studentId = decoded['studentId'];
          final authorName = decoded['authorName'];
          final slideNumber = decoded['slideNumber'];
          if (text is! String ||
              studentId is! String ||
              (authorName != null && authorName is! String) ||
              (slideNumber != null && slideNumber is! int)) {
            return;
          }
          _presentation.classroom.submitQuestion(
            text: text,
            authorName: authorName as String? ?? '',
            studentId: studentId,
            slideNumber: slideNumber as int?,
          );
        case 'question_upvote':
          final questionId = decoded['questionId'];
          final studentId = decoded['studentId'];
          if (questionId is! String || studentId is! String) {
            return;
          }
          _presentation.classroom.toggleQuestionUpvote(
            questionId: questionId,
            studentId: studentId,
          );
        case 'hand_raise':
          final raised = decoded['raised'];
          final studentId = decoded['studentId'];
          final name = decoded['name'];
          if (raised is! bool ||
              studentId is! String ||
              (name != null && name is! String)) {
            return;
          }
          _presentation.classroom.setHandRaised(
            studentId: studentId,
            raised: raised,
            name: name as String? ?? '',
          );
      }
    } catch (_) {
      // Ignore malformed viewer messages safely.
    }
  }

  void _publishRemote() {
    if (!_remoteEnabled || !_presentation.snapshot.status.isActive) return;
    if (_remoteClients.isEmpty) {
      _lastRemotePayload = null;
      return;
    }
    final state = _remoteState();
    final signature = _remoteSignature(state);
    if (signature == _lastRemotePayload) return;
    _lastRemotePayload = signature;
    final message = jsonEncode(state);
    for (final socket in _remoteClients.toList()) {
      try {
        socket.add(message);
      } catch (_) {
        _removeRemote(socket);
      }
    }
  }

  String _remoteSignature(Map<String, Object?> state) {
    final stopwatch = state['stopwatch'] as Map<String, Object?>;
    final timer = state['timer'] as Map<String, Object?>?;
    return jsonEncode({
      ...state,
      if (stopwatch['running'] == true)
        'stopwatch': {...stopwatch, 'elapsedMs': 0},
      if (timer != null && timer['status'] == 'running')
        'timer': {...timer, 'remainingMs': 0},
    });
  }

  void _closeRemoteClients(int code, String reason) {
    if (_remoteLaserOwner != null) {
      _remoteLaserOwner = null;
      _presentation.setLaser(null);
    }
    _lastRemotePayload = null;
    for (final socket in _remoteClients.toList()) {
      _remoteClients.remove(socket);
      unawaited(socket.close(code, reason));
    }
  }

  void _removeRemote(WebSocket socket) {
    _remoteClients.remove(socket);
    if (_remoteLaserOwner == socket) {
      _remoteLaserOwner = null;
      _presentation.setLaser(null);
    }
    if (_remoteClients.isEmpty) {
      _lastRemotePayload = null;
    }
  }

  bool _executeRemoteCommand(
    Map<dynamic, dynamic> command, {
    WebSocket? sourceSocket,
  }) {
    final action = command['action'];
    switch (action) {
      case 'next':
        _presentation.next();
        return true;
      case 'previous':
        _presentation.previous();
        return true;
      case 'black':
        final value = command['value'];
        if (value != null && value is! bool) return false;
        if (value is bool) {
          if (_presentation.snapshot.isBlack != value) {
            _presentation.toggleBlack();
          }
        } else {
          _presentation.toggleBlack();
        }
        return true;
      case 'whiteboard':
        final value = command['value'];
        if (value != null && value is! bool) return false;
        if (value is bool) {
          if (_presentation.snapshot.isWhiteboard != value) {
            _presentation.toggleWhiteboard();
          }
        } else {
          _presentation.toggleWhiteboard();
        }
        return true;
      case 'whiteboardPage':
        final page = command['value'];
        if (!_presentation.snapshot.isWhiteboard ||
            page is! int ||
            page < 0 ||
            page >= _presentation.snapshot.whiteboardPageCount) {
          return false;
        }
        _presentation.selectWhiteboardPage(page);
        return true;
      case 'whiteboardAddPage':
        if (!_presentation.snapshot.isWhiteboard) return false;
        _presentation.addWhiteboardPage();
        return true;
      case 'timerStart':
        final seconds = command['seconds'];
        if (seconds is! int ||
            seconds < 1 ||
            seconds > 86400 ||
            _presentation.classroom.timer != null) {
          return false;
        }
        _presentation.classroom.startTimer(
          duration: Duration(seconds: seconds),
        );
        return true;
      case 'timerPause':
        _presentation.classroom.pauseTimer();
        return true;
      case 'timerResume':
        _presentation.classroom.resumeTimer();
        return true;
      case 'timerAddMinute':
        if (_presentation.classroom.timer == null) return false;
        _presentation.classroom.addTimerTime(const Duration(minutes: 1));
        return true;
      case 'timerClear':
        _presentation.classroom.clearTimer();
        return true;
      case 'stopwatchRunning':
        final running = command['value'];
        if (running is! bool) return false;
        _presentation.classroom.lessonClock.setRunning(running);
        return true;
      case 'stopwatchReset':
        _presentation.classroom.lessonClock.reset();
        return true;
      case 'stopwatchGoal':
        final minutes = command['value'];
        if (minutes != null &&
            (minutes is! int || minutes < 1 || minutes > 1440)) {
          return false;
        }
        _presentation.classroom.lessonClock.setGoal(
          minutes is int ? Duration(minutes: minutes) : null,
        );
        return true;
      case 'pollStart':
        final preset = command['preset'];
        if (preset is! String ||
            !['yesNo', 'abcd', 'pulse'].contains(preset) ||
            _presentation.classroom.poll != null) {
          return false;
        }
        _presentation.classroom.startPoll(PollPreset.values.byName(preset));
        return true;
      case 'pollClose':
        _presentation.classroom.closePoll();
        return true;
      case 'pollReopen':
        _presentation.classroom.reopenPoll();
        return true;
      case 'pollProjection':
        final visible = command['value'];
        if (visible is! bool || _presentation.classroom.poll == null) {
          return false;
        }
        _presentation.classroom.setPollProjection(visible);
        return true;
      case 'pollClear':
        _presentation.classroom.clearPoll();
        return true;
      case 'goToSlide':
        final value = command['value'];
        final snapshot = _presentation.snapshot;
        final slides = snapshot.presentation?.slides ?? const <Slide>[];
        if (snapshot.isWhiteboard ||
            value is! int ||
            value < 0 ||
            value >= slides.length ||
            slides[value].hidden) {
          return false;
        }
        _presentation.selectSlide(value);
        return true;
      case 'projectionQr':
        final value = command['value'];
        if (value != null && value is! bool) return false;
        final qr =
            projectionQrState?.call() ?? (available: false, visible: false);
        if (qr.available && (value == null || value != qr.visible)) {
          onToggleProjectionQr?.call();
          _publishRemote();
        }
        return true;
      case 'laser':
        final active = command['active'];
        final mode = command['mode'];
        if (mode != null && mode != 'laser' && mode != 'spotlight') {
          return false;
        }
        final tracing = command['tracing'];
        final x = command['x'];
        final y = command['y'];
        if (active != null && active is! bool) return false;
        if (tracing != null && tracing is! bool) return false;
        if (active == false || (x == null && y == null && active != true)) {
          _remoteLaserOwner = null;
          _presentation.setLaser(null);
          return true;
        }
        if (x is! num || y is! num || !x.isFinite || !y.isFinite) {
          return false;
        }
        final dx = x.toDouble();
        final dy = y.toDouble();
        if (dx < 0.0 || dx > 1.0 || dy < 0.0 || dy > 1.0) {
          return false;
        }
        if (!_presentation.snapshot.isBlack &&
            _presentation.snapshot.status.isActive) {
          _remoteLaserOwner = sourceSocket;
        }
        final configuredAppearance =
            laserAppearance?.call() ?? defaultLaserAppearance;
        _presentation.setLaser(
          (x: dx, y: dy),
          appearance: mode == 'spotlight'
              ? (
                  shape: LaserShape.spotlight,
                  color: configuredAppearance.color,
                  size: configuredAppearance.size,
                )
              : configuredAppearance,
          tracing: mode != 'spotlight' && ((tracing as bool?) ?? false),
        );
        return true;
      default:
        return false;
    }
  }

  void _handleRemoteSocketMessage(WebSocket socket, Object? data) {
    if (data is! String ||
        data.length > 512 ||
        utf8.encode(data).length > 512) {
      return;
    }
    if (!_remoteEnabled || !_presentation.snapshot.status.isActive) return;
    if (!_remoteClients.contains(socket)) return;
    try {
      final decoded = jsonDecode(data);
      if (decoded is Map) {
        _executeRemoteCommand(decoded, sourceSocket: socket);
      }
    } catch (_) {
      // Ignore malformed remote WebSocket payloads safely.
    }
  }

  void _broadcast(Map<String, Object?> payload, {bool laserOnly = false}) {
    if (_clients.isEmpty) return;
    final message = jsonEncode(payload);
    for (final client in _clients.entries.toList()) {
      if (laserOnly && !client.value) continue;
      try {
        client.key.add(message);
      } catch (_) {
        _remove(client.key);
      }
    }
  }

  void _remove(WebSocket socket) {
    _annotationClients.remove(socket);
    if (_clients.remove(socket) != null) notifyListeners();
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    try {
      response.headers.set('X-Content-Type-Options', 'nosniff');
      if (request.uri.path == '/remote') {
        final cookieValid =
            _remoteEnabled &&
            _remoteToken != null &&
            request.cookies.any(
              (cookie) =>
                  cookie.name == 'remote_session' &&
                  cookie.value == _remoteToken,
            );
        if ((!_isValidRemoteToken(request) && !cookieValid) ||
            !_presentation.snapshot.status.isActive) {
          response.statusCode = HttpStatus.unauthorized;
          response.headers.contentType = ContentType.text;
          response.write('Acesso não autorizado.');
        } else if (request.method != 'GET') {
          response.statusCode = HttpStatus.methodNotAllowed;
        } else {
          response.cookies.add(
            Cookie('remote_session', _remoteToken!)
              ..httpOnly = true
              ..sameSite = SameSite.strict
              ..path = '/remote',
          );
          response.headers.contentType = ContentType.html;
          response.headers.set('Cache-Control', 'no-store');
          response.write(
            await (loadRemoteHtml?.call() ??
                rootBundle.loadString('assets/remote.html')),
          );
        }
        await response.close();
        return;
      }
      if (request.uri.path == '/remote/ws') {
        response.headers.set('Cache-Control', 'no-store');
        if (!_isValidRemoteToken(request) ||
            !_presentation.snapshot.status.isActive) {
          response.statusCode = HttpStatus.unauthorized;
          await response.close();
          return;
        }
        if (request.method != 'GET') {
          response.statusCode = HttpStatus.methodNotAllowed;
          await response.close();
          return;
        }
        if (!WebSocketTransformer.isUpgradeRequest(request)) {
          response.statusCode = HttpStatus.badRequest;
          await response.close();
          return;
        }
        final socket = await WebSocketTransformer.upgrade(request);
        socket.pingInterval = const Duration(seconds: 15);
        _remoteClients.add(socket);
        final initial = _remoteState();
        _lastRemotePayload = _remoteSignature(initial);
        socket.add(jsonEncode(initial));
        socket.listen(
          (data) => _handleRemoteSocketMessage(socket, data),
          onDone: () => _removeRemote(socket),
          onError: (Object _) => _removeRemote(socket),
          cancelOnError: true,
        );
        return;
      }
      if (request.uri.path == '/remote/state' ||
          request.uri.path == '/remote/command' ||
          request.uri.path == '/remote/preview' ||
          request.uri.path == '/remote/next-preview' ||
          request.uri.path == '/remote/thumb') {
        response.headers.set('Cache-Control', 'no-store');
        if (!_isValidRemoteToken(request) ||
            !_presentation.snapshot.status.isActive) {
          response.statusCode = HttpStatus.unauthorized;
        } else if (request.uri.path == '/remote/state' &&
            request.method == 'GET') {
          response.headers.contentType = ContentType.json;
          response.write(jsonEncode(_remoteState()));
        } else if (request.uri.path == '/remote/preview' &&
            request.method == 'GET') {
          final snapshot = _presentation.snapshot;
          final frame = snapshot.currentFrame;
          final key =
              '${snapshot.presentation?.version}:${snapshot.slideIndex}:${snapshot.stepIndex}';
          if (frame == null ||
              snapshot.isBlack ||
              snapshot.isWhiteboard ||
              request.uri.queryParameters['frame'] != key) {
            response.statusCode = 404;
          } else {
            final ready =
                frame.preparation == null ||
                frame.preparation!.result == true ||
                await frame.preparation!.ready;
            final current = _presentation.snapshot;
            if (!_isValidRemoteToken(request) ||
                !current.status.isActive ||
                current.isBlack ||
                current.isWhiteboard ||
                current.presentation?.version !=
                    snapshot.presentation?.version ||
                current.position != snapshot.position) {
              response.statusCode = 404;
            } else if (!ready || !await File(frame.path).exists()) {
              response.statusCode = 503;
            } else {
              response.headers.set('Content-Type', _mime(frame.fileName));
              await response.addStream(File(frame.path).openRead());
            }
          }
        } else if (request.uri.path == '/remote/next-preview' &&
            request.method == 'GET') {
          final snapshot = _presentation.snapshot;
          final deck = snapshot.presentation;
          final nextPos = snapshot.nextPosition;
          final frame =
              (deck != null && nextPos != null && !snapshot.isWhiteboard)
              ? deck.slides[nextPos.slideIndex].frames[nextPos.stepIndex]
              : null;
          final key = frame == null
              ? null
              : '${deck!.version}:${nextPos!.slideIndex}:${nextPos.stepIndex}';
          if (frame == null ||
              key == null ||
              request.uri.queryParameters['frame'] != key) {
            response.statusCode = 404;
          } else {
            frame.preparation?.prioritize();
            final ready =
                frame.preparation == null ||
                frame.preparation!.result == true ||
                await frame.preparation!.ready;
            final current = _presentation.snapshot;
            if (!_isValidRemoteToken(request) || !current.status.isActive) {
              response.statusCode = HttpStatus.unauthorized;
            } else if (current.isWhiteboard ||
                current.presentation?.version != deck!.version ||
                current.nextPosition != nextPos) {
              response.statusCode = 404;
            } else if (!ready || !await File(frame.path).exists()) {
              response.statusCode = 503;
            } else {
              final thumb = await _thumbnailBytes(
                deck.version,
                frame,
                File(frame.path),
              );
              final latest = _presentation.snapshot;
              if (!_isValidRemoteToken(request) || !latest.status.isActive) {
                response.statusCode = HttpStatus.unauthorized;
              } else if (latest.isWhiteboard ||
                  latest.presentation?.version != deck.version ||
                  latest.nextPosition != nextPos) {
                response.statusCode = HttpStatus.notFound;
              } else {
                response.headers.set('Content-Type', thumb.mime);
                response.add(thumb.bytes);
              }
            }
          }
        } else if (request.uri.path == '/remote/thumb' &&
            request.method == 'GET') {
          final snapshot = _presentation.snapshot;
          final deck = snapshot.presentation;
          final version = request.uri.queryParameters['version'];
          final slideParam = request.uri.queryParameters['slide'];
          final slideIndex = slideParam == null
              ? null
              : int.tryParse(slideParam);
          if (deck == null ||
              version != deck.version ||
              slideIndex == null ||
              slideIndex < 0 ||
              slideIndex >= deck.slides.length ||
              deck.slides[slideIndex].hidden) {
            response.statusCode = 404;
          } else {
            final frame = deck.slides[slideIndex].frames.last;
            frame.preparation?.prioritize();
            final ready =
                frame.preparation == null ||
                frame.preparation!.result == true ||
                await frame.preparation!.ready;
            final current = _presentation.snapshot;
            if (!_isValidRemoteToken(request) || !current.status.isActive) {
              response.statusCode = HttpStatus.unauthorized;
            } else if (current.presentation?.version != deck.version ||
                slideIndex >= current.presentation!.slides.length ||
                current.presentation!.slides[slideIndex].frames.last.fileName !=
                    frame.fileName) {
              response.statusCode = 404;
            } else if (!ready || !await File(frame.path).exists()) {
              response.statusCode = 503;
            } else {
              response.headers.set('Cache-Control', 'private, max-age=300');
              final thumb = await _thumbnailBytes(
                deck.version,
                frame,
                File(frame.path),
              );
              final latest = _presentation.snapshot;
              final slides = latest.presentation?.slides;
              if (!_isValidRemoteToken(request) || !latest.status.isActive) {
                response.statusCode = HttpStatus.unauthorized;
              } else if (latest.presentation?.version != deck.version ||
                  slides == null ||
                  slideIndex >= slides.length ||
                  slides[slideIndex].hidden ||
                  slides[slideIndex].frames.last.fileName != frame.fileName) {
                response.statusCode = HttpStatus.notFound;
              } else {
                response.headers.set('Content-Type', thumb.mime);
                response.add(thumb.bytes);
              }
            }
          }
        } else if (request.uri.path == '/remote/command' &&
            request.method == 'POST') {
          final body = await utf8.decoder.bind(request).join();
          if (!_isValidRemoteToken(request) ||
              !_presentation.snapshot.status.isActive) {
            response.statusCode = HttpStatus.unauthorized;
          } else if (body.length > 512 || utf8.encode(body).length > 512) {
            response.statusCode = 400;
          } else {
            Object? decoded;
            try {
              decoded = jsonDecode(body);
            } on FormatException {
              decoded = null;
            }
            if (decoded is! Map || !_executeRemoteCommand(decoded)) {
              response.statusCode = 400;
            } else {
              response.headers.contentType = ContentType.json;
              response.write(jsonEncode(_remoteState()));
            }
          }
        } else {
          response.statusCode = 405;
        }
        await response.close();
        return;
      }
      if (_remoteEnabled &&
          _presentation.snapshot.status == PresentationStatus.local) {
        response.statusCode = 404;
        await response.close();
        return;
      }
      if (request.uri.path == '/ws') {
        if (!WebSocketTransformer.isUpgradeRequest(request)) {
          response.statusCode = 400;
          await response.close();
          return;
        }
        final socket = await WebSocketTransformer.upgrade(request);
        socket.pingInterval = const Duration(seconds: 15);
        final supportsLaser = request.uri.queryParameters['laser'] == '1';
        _clients[socket] = supportsLaser;
        if (request.uri.queryParameters['annotations'] == '1') {
          _annotationClients.add(socket);
        }
        notifyListeners();
        socket.add(jsonEncode(_encodeSnapshot(_presentation.audienceSnapshot)));
        if (supportsLaser &&
            _presentation.audienceSnapshot.status ==
                PresentationStatus.presenting &&
            _presentation.laser.value != null) {
          socket.add(jsonEncode(_laserMessage()));
        }
        // No viewer message is interpreted as a presentation command.
        // Only poll_vote messages are accepted while presenting.
        socket.listen(
          _handleViewerSocketMessage,
          onDone: () => _remove(socket),
          onError: (Object _) => _remove(socket),
          cancelOnError: true,
        );
        return;
      }
      if (request.method != 'GET' && request.method != 'HEAD') {
        response.statusCode = HttpStatus.methodNotAllowed;
        response.headers.set('Allow', 'GET, HEAD');
        await response.close();
        return;
      }
      if (request.uri.path == '/health' ||
          request.uri.path == '/api/presentation') {
        response.headers.contentType = ContentType.json;
        response.headers.set('Cache-Control', 'no-store');
        if (request.method != 'HEAD') {
          response.write(
            jsonEncode(
              request.uri.path == '/health'
                  ? {'status': 'ok', 'connections': connections}
                  : _encodeSnapshot(_presentation.audienceSnapshot),
            ),
          );
        }
        await response.close();
        return;
      }
      final segments = request.uri.pathSegments;
      if (segments.isNotEmpty && segments.first == 'slides') {
        final snapshot = _presentation.audienceSnapshot;
        final deck = snapshot.presentation;
        response.headers.set('Cache-Control', 'no-store');
        if (deck == null ||
            segments.length != 3 ||
            segments[1] != deck.version) {
          response.statusCode = 404;
          await response.close();
          return;
        }
        // Resolve only exact filenames recorded in the manifest, never arbitrary disk paths.
        SlideFrame? selected;
        var selectedIndex = -1, selectedStep = -1;
        var isWhiteboardImage = false;
        for (
          var index = 0;
          index < deck.slides.length && selected == null;
          index++
        ) {
          for (var step = 0; step < deck.slides[index].frames.length; step++) {
            if (!AudienceSnapshotMessage.allowsFrame(snapshot, index, step)) {
              continue;
            }
            final frame = deck.slides[index].frames[step];
            if (frame.fileName == segments[2]) {
              selected = frame;
              selectedIndex = index;
              selectedStep = step;
              break;
            }
          }
        }
        if (selected == null &&
            snapshot.isWhiteboard &&
            snapshot.status == PresentationStatus.presenting &&
            !snapshot.isBlack &&
            snapshot.whiteboardImage?.fileName == segments[2]) {
          selected = snapshot.whiteboardImage;
          isWhiteboardImage = true;
        }
        if (selected == null) {
          response.statusCode = 404;
          await response.close();
          return;
        }
        final preparation = selected.preparation;
        final ready =
            preparation == null ||
            preparation.result == true ||
            await preparation.ready;
        final file = File(selected.path);
        final stat = ready ? await file.stat() : null;
        // The teacher can change permissions while the page or file is loading.
        final current = _presentation.audienceSnapshot;
        final stillAllowed = isWhiteboardImage
            ? current.presentation == deck &&
                  current.status == PresentationStatus.presenting &&
                  !current.isBlack &&
                  current.isWhiteboard &&
                  current.whiteboardImage?.fileName == segments[2]
            : current.presentation == deck &&
                  AudienceSnapshotMessage.allowsFrame(
                    current,
                    selectedIndex,
                    selectedStep,
                  );
        if (!stillAllowed) {
          response.statusCode = HttpStatus.notFound;
          await response.close();
          return;
        }
        if (stat == null || stat.type != FileSystemEntityType.file) {
          response.statusCode = ready
              ? HttpStatus.notFound
              : HttpStatus.serviceUnavailable;
          await response.close();
          return;
        }
        final isThumb = request.uri.queryParameters['thumb'] == '1';
        File? variant;
        FileStat? variantStat;
        if (!isThumb &&
            stat.size >= wifiImageThreshold &&
            selected.fileName.toLowerCase().endsWith('.png')) {
          final resolved = await _resolveWifiVariant(
            deck.version,
            selected.fileName,
            file,
            stat.size,
          );
          if (resolved != null) {
            final info = await resolved.stat();
            if (info.type == FileSystemEntityType.file && info.size > 0) {
              variant = resolved;
              variantStat = info;
            }
          }
        }
        final digest = sha256.convert(
          utf8.encode(
            jsonEncode([
              deck.version,
              selected.fileName,
              isThumb
                  ? 'thumb'
                  : variant == null
                  ? 'full'
                  : 'wifi-jpeg',
            ]),
          ),
        );
        final etag = '"$digest"';
        response.headers.set('Cache-Control', 'private, no-cache');
        response.headers.set('ETag', etag);
        final validators = request.headers[HttpHeaders.ifNoneMatchHeader];
        if (validators != null &&
            validators.expand((value) => value.split(',')).any((value) {
              final tag = value.trim();
              return tag == etag || tag == 'W/$etag' || tag == '*';
            })) {
          response.statusCode = HttpStatus.notModified;
          await response.close();
          return;
        }
        if (isThumb) {
          final thumb = await _thumbnailBytes(deck.version, selected, file);
          response.headers.set('Content-Type', thumb.mime);
          response.contentLength = thumb.bytes.length;
          if (request.method != 'HEAD') response.add(thumb.bytes);
          await response.close();
          return;
        }
        response.headers.set(
          'Content-Type',
          variant == null ? _mime(selected.fileName) : 'image/jpeg',
        );
        response.contentLength = variantStat?.size ?? stat.size;
        if (request.method != 'HEAD') {
          await response.addStream((variant ?? file).openRead());
        }
        await response.close();
        return;
      }
      var path = Uri.decodeComponent(request.uri.path);
      if (path == '/') path = '/index.html';
      if (path.endsWith('.gz')) {
        response.statusCode = HttpStatus.notFound;
        await response.close();
        return;
      }
      final relative = path.substring(1);
      final normalized = relative.replaceAll('/', '\\');
      final original = _viewer[relative] ?? _viewer[normalized];
      final compressed = _viewer['$relative.gz'] ?? _viewer['$normalized.gz'];
      if (original == null && compressed == null) {
        response.statusCode = 404;
        await response.close();
        return;
      }
      if (compressed != null) {
        response.headers.set(
          HttpHeaders.varyHeader,
          HttpHeaders.acceptEncodingHeader,
        );
      }
      final useGzip = compressed != null && _acceptsGzip(request);
      final asset = useGzip
          ? compressed
          : (original ?? Uint8List.fromList(gzip.decode(compressed!)));
      if (useGzip) {
        response.headers.set(HttpHeaders.contentEncodingHeader, 'gzip');
      }
      response.headers.set('Content-Type', _mime(path));
      response.headers.set(
        'Cache-Control',
        path.endsWith('.html') || path.endsWith('.js') || path.endsWith('.json')
            ? 'no-store'
            : 'private, max-age=3600',
      );
      response.contentLength = asset.length;
      if (request.method != 'HEAD') response.add(asset);
      await response.close();
    } catch (error) {
      debugPrint('HTTP request failed: $error');
      try {
        response.statusCode = 500;
        await response.close();
      } catch (_) {
        /* Disconnected reader. */
      }
    }
  }

  Future<File?> _resolveWifiVariant(
    String version,
    String fileName,
    File file,
    int pngSize,
  ) async {
    if (_wifiVariantVersion != version) {
      _nonWifiEligible.clear();
      _wifiVariantVersion = version;
    }
    final candidate = wifiSlideVariant(file.path);
    final info = await candidate.stat();
    if (info.type == FileSystemEntityType.file && info.size > 0) {
      return candidate;
    }
    final cacheKey = '$version/$fileName';
    if (_nonWifiEligible.contains(cacheKey)) return null;
    final pending = _pendingWifiVariants.putIfAbsent(
      cacheKey,
      () => ensureWifiSlideVariantFromPngFile(file, pngSize),
    );
    try {
      final result = await pending;
      if (result == null &&
          _wifiVariantVersion == version &&
          identical(_pendingWifiVariants[cacheKey], pending)) {
        _nonWifiEligible.add(cacheKey);
      }
      return result;
    } finally {
      if (identical(_pendingWifiVariants[cacheKey], pending)) {
        _pendingWifiVariants.remove(cacheKey);
      }
    }
  }

  Future<({Uint8List bytes, String mime})> _thumbnailBytes(
    String version,
    SlideFrame selected,
    File file,
  ) async {
    if (_thumbCacheVersion != version) {
      _thumbCache.clear();
      _thumbCacheVersion = version;
    }
    final cacheKey = '$version/${selected.fileName}';
    final cached = _thumbCache[cacheKey];
    if (cached != null) return cached;
    final pending = _pendingThumbnails.putIfAbsent(
      cacheKey,
      () => _renderThumbnail(selected, file),
    );
    try {
      final entry = await pending;
      if (_thumbCacheVersion == version &&
          identical(_pendingThumbnails[cacheKey], pending)) {
        _thumbCache[cacheKey] = entry;
      }
      return entry;
    } finally {
      if (identical(_pendingThumbnails[cacheKey], pending)) {
        _pendingThumbnails.remove(cacheKey);
      }
    }
  }

  bool _acceptsGzip(HttpRequest request) {
    double? gzipQuality, wildcardQuality;
    final values =
        request.headers[HttpHeaders.acceptEncodingHeader] ?? const [];
    for (final item in values.expand((value) => value.split(','))) {
      final fields = item
          .toLowerCase()
          .split(';')
          .map((field) => field.trim())
          .toList();
      final quality = fields.length == 1
          ? 1.0
          : double.tryParse(
                  fields[1].startsWith('q=') ? fields[1].substring(2) : '',
                ) ??
                0;
      if (fields.first == 'gzip') gzipQuality = quality.toDouble();
      if (fields.first == '*') wildcardQuality = quality.toDouble();
    }
    return (gzipQuality ?? wildcardQuality ?? 0) > 0;
  }

  Future<({Uint8List bytes, String mime})> _renderThumbnail(
    SlideFrame selected,
    File file,
  ) async {
    final original = await file.readAsBytes();
    var bytes = original;
    var mime = _mime(selected.fileName);
    if (max(selected.width, selected.height) > 320) {
      try {
        final codec = await ui.instantiateImageCodec(
          original,
          targetWidth: selected.width >= selected.height ? 320 : null,
          targetHeight: selected.height > selected.width ? 320 : null,
        );
        try {
          final image = (await codec.getNextFrame()).image;
          try {
            final encoded = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            if (encoded != null && encoded.lengthInBytes < original.length) {
              bytes = encoded.buffer.asUint8List(
                encoded.offsetInBytes,
                encoded.lengthInBytes,
              );
              mime = 'image/png';
            }
          } finally {
            image.dispose();
          }
        } finally {
          codec.dispose();
        }
      } catch (_) {
        // Fall back to original bytes when decoding fails (e.g. dummy test files).
      }
    }
    return (bytes: bytes, mime: mime);
  }

  String _mime(String path) {
    final extension = path.split('.').last.toLowerCase();
    return switch (extension) {
      'html' => 'text/html; charset=utf-8',
      'js' => 'application/javascript; charset=utf-8',
      'json' => 'application/json',
      'wasm' => 'application/wasm',
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      'svg' => 'image/svg+xml',
      'ttf' => 'font/ttf',
      'woff2' => 'font/woff2',
      'otf' => 'font/otf',
      'bin' => 'application/octet-stream',
      _ => 'application/octet-stream',
    };
  }

  Future<void> stop() async {
    if (_remoteLaserOwner != null) {
      _remoteLaserOwner = null;
      _presentation.setLaser(null);
    }
    for (final socket in _remoteClients.toList()) {
      _remoteClients.remove(socket);
      await socket.close(
        WebSocketStatus.goingAway,
        'Compartilhamento encerrado',
      );
    }
    _lastRemotePayload = null;
    disableRemote();
    _presentation.removeListener(_publish);
    _presentation.laser.removeListener(_publishLaser);
    _presentation.annotations.removeListener(_publishAnnotations);
    _presentation.classroom.removeListener(_publishClassroom);
    _presentation.classroom.lessonClock.removeListener(_publishRemote);
    appearance?.removeListener(_publishAppearance);
    for (final socket in _clients.keys.toList()) {
      await socket.close(
        WebSocketStatus.goingAway,
        'Compartilhamento encerrado',
      );
    }
    _clients.clear();
    _annotationClients.clear();
    _thumbCache.clear();
    _pendingThumbnails.clear();
    _thumbCacheVersion = null;
    _pendingWifiVariants.clear();
    _nonWifiEligible.clear();
    _wifiVariantVersion = null;
    await _server?.close(force: true);
    _server = null;
    _viewer = {};
    notifyListeners();
  }
}

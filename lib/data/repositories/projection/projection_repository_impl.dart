import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:result_dart/result_dart.dart';

import '../../../core/exceptions/app_exception.dart';
import '../../../domain/entities/presentation.dart';
import '../../../domain/entities/appearance_theme.dart';
import '../../../domain/entities/projection.dart';
import '../../services/projection/projection_window_service.dart';
import '../presentation/presentation_repository.dart';
import 'projection_repository.dart';

class ProjectionRepositoryImpl extends ChangeNotifier
    implements ProjectionRepository {
  ProjectionRepositoryImpl(
    this._presentation,
    this._window, {
    this.appearance,
  }) {
    _window.addListener(_changed);
    _presentation.addListener(_publish);
    _presentation.laser.addListener(_publish);
    _presentation.annotations.addListener(_publish);
    _presentation.classroom.addListener(_publish);
    appearance?.addListener(_publish);
    _window.onCommand = _command;
    _window.onError = (message) {
      _warning = message;
      _changed();
    };
  }
  final PresentationRepository _presentation;
  final ProjectionWindowService _window;
  final ValueListenable<AppearanceTheme>? appearance;
  bool _busy = false, _disposed = false, _sending = false;
  String? _warning;
  ProjectionSnapshot? _pending;
  var _invitation = (
    mode: ProjectionInvitationMode.off,
    url: null as String?,
  );
  @override
  VoidCallback? onToggleInvitation;
  @override
  List<ProjectionMonitor> get monitors => _window.monitors;
  @override
  String? get selectedMonitorId => _window.selectedMonitorId;
  @override
  bool get isOpen => _window.isOpen;
  @override
  bool get busy => _busy;
  @override
  String? get warning => _warning ?? _window.warning;
  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  Future<void> initialize() async {
    try {
      await _window.initialize();
    } catch (_) {
      _warning =
          'Não foi possível detectar os monitores. Tente atualizar a lista.';
      _changed();
    }
  }

  @override
  Future<void> refreshMonitors() async {
    try {
      await _window.refreshMonitors();
    } catch (_) {
      _warning = 'Não foi possível atualizar os monitores.';
      _changed();
    }
  }

  AsyncResult<Unit> _operate(Future<void> Function() action) async {
    if (_busy || _disposed) {
      return const Failure(AppException('Aguarde a operação da projeção.'));
    }
    _busy = true;
    _warning = null;
    _changed();
    try {
      await action();
      return Success(unit);
    } catch (error, stack) {
      debugPrint('Projection operation failed: $error\n$stack');
      _warning =
          'Não foi possível atualizar a projeção. Tente abrir novamente.';
      return Failure(AppException(_warning!, error));
    } finally {
      _busy = false;
      _changed();
    }
  }

  @override
  AsyncResult<Unit> selectMonitor(String id) =>
      _operate(() => _window.selectMonitor(id));
  @override
  AsyncResult<Unit> open() async {
    final result = await _operate(() => _window.open(_snapshot));
    if (result.isSuccess()) _publish();
    return result;
  }

  @override
  AsyncResult<Unit> close() => _operate(_window.close);

  void _command(String command) {
    if (_disposed) return;
    if (command == 'close') {
      unawaited(close());
      return;
    }
    final snapshot = _presentation.snapshot;
    if (!snapshot.status.isActive) return;
    switch (command) {
      case 'next':
        _presentation.next();
      case 'previous':
        _presentation.previous();
      case 'whiteboard':
        _presentation.toggleWhiteboard();
      case 'black':
        _presentation.toggleBlack();
      case 'invitation':
        onToggleInvitation?.call();
    }
  }

  @override
  void setInvitation({required ProjectionInvitationMode mode, String? url}) {
    final invitation = (
      mode: mode,
      url: mode != ProjectionInvitationMode.off ? url : null,
    );
    if (_invitation == invitation) return;
    _invitation = invitation;
    _publish();
  }

  ProjectionSnapshot get _snapshot => ProjectionSnapshot.fromPresentation(
    _presentation.snapshot,
    laser: _presentation.laser.value,
    annotations: _presentation.annotations.visibleMarks(
      _presentation.snapshot.annotationFrame,
    ),
    invitationMode: _invitation.mode,
    invitationUrl: _invitation.url,
    appearance: appearance?.value ?? AppearanceTheme.standard,
    timer: _presentation.classroom.timer,
    poll: _presentation.classroom.poll,
    projectedQuestion: _presentation.classroom.projectedQuestion,
  );

  PagePreparation? _awaitingPage;

  void _onPagePreparationChanged() {
    if (_disposed || !_window.isOpen) return;
    _publish();
  }

  void _publish() {
    if (_disposed || !_window.isOpen) return;
    final page = _presentation.snapshot.currentFrame?.preparation;
    if (page != _awaitingPage) {
      _awaitingPage?.removeListener(_onPagePreparationChanged);
      _awaitingPage = page;
      _awaitingPage?.addListener(_onPagePreparationChanged);
    }
    _pending = _snapshot;
    if (!_sending) unawaited(_drain());
  }

  Future<void> _drain() async {
    _sending = true;
    try {
      while (!_disposed && _pending != null && _window.isOpen) {
        final snapshot = _pending!;
        _pending = null;
        await _window.send(snapshot);
      }
    } catch (_) {
      _warning =
          'A projeção perdeu a conexão. Feche e abra a projeção novamente.';
      _changed();
    } finally {
      _sending = false;
    }
  }

  @override
  Future<void> shutdown() async {
    if (_disposed) return;
    _disposed = true;
    try {
      await _window.shutdown();
    } catch (_) {
      _disposed = false;
      rethrow;
    }
    _awaitingPage?.removeListener(_onPagePreparationChanged);
    _awaitingPage = null;
    _presentation.removeListener(_publish);
    _presentation.laser.removeListener(_publish);
    _presentation.annotations.removeListener(_publish);
    _presentation.classroom.removeListener(_publish);
    appearance?.removeListener(_publish);
    _window.removeListener(_changed);
    _window.onCommand = null;
    _window.onError = null;
    dispose();
  }
}

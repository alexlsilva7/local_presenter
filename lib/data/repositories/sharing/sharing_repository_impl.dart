import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:result_dart/result_dart.dart';

import '../../../core/exceptions/app_exception.dart';
import '../../../domain/entities/laser.dart';
import '../../../domain/entities/presentation.dart';
import '../../services/network/network_service.dart';
import '../../services/server/lan_server_service.dart';
import 'sharing_repository.dart';

class SharingRepositoryImpl extends ChangeNotifier
    implements SharingRepository {
  SharingRepositoryImpl(this._server, this._network) {
    _server.addListener(notifyListeners);
    _timer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => unawaited(refreshAddresses()),
    );
  }
  final LanServerService _server;
  final NetworkService _network;
  bool get remoteEnabled => _server.remoteEnabled;
  String? get remoteToken => _server.remoteToken;
  void enableRemote() => _server.enableRemote();
  void regenerateRemoteToken() => _server.regenerateRemoteToken();
  void disableRemote() => _server.disableRemote();
  void bindRemoteCallbacks({
    required ({bool available, bool visible}) Function() readProjectionQr,
    required VoidCallback onToggleProjectionQr,
    required LaserAppearance Function() readLaserAppearance,
  }) {
    _server.projectionQrState = readProjectionQr;
    _server.onToggleProjectionQr = onToggleProjectionQr;
    _server.laserAppearance = readLaserAppearance;
  }

  void notifyRemoteStateChanged() => _server.notifyRemoteStateChanged();
  String? get remoteUrl =>
      remoteToken != null && url != null
          ? '${url}remote?token=$remoteToken'
          : null;
  Timer? _timer;
  bool _refreshing = false;
  List<NetworkAddress> _addresses = [];
  String? _address;
  String? _warning;
  @override
  bool get isRunning => _server.isRunning;
  @override
  int get connections => _server.connections;
  @override
  int get port => _server.port;
  @override
  List<NetworkAddress> get addresses => List.unmodifiable(_addresses);
  @override
  String? get address => _address;
  @override
  String? get warning => _warning;
  @override
  String? get url =>
      isRunning && _address != null ? 'http://$_address:$port/' : null;
  @override
  Future<void> refreshAddresses() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final next = await _network.addresses();
      if (_warning?.startsWith('Não foi possível consultar a rede:') == true) {
        _warning = null;
        notifyListeners();
      }
      if (!listEquals(
        next.map((n) => n.address).toList(),
        _addresses.map((n) => n.address).toList(),
      )) {
        _addresses = next;
        if (!next.any((n) => n.address == _address)) {
          final hadAddress = _address != null;
          _address = next.isEmpty ? null : next.first.address;
          _warning = next.isEmpty
              ? 'Nenhuma rede local encontrada. Conecte o computador ao Wi-Fi ou Ethernet.'
              : hadAddress
              ? 'O endereço mudou. Mostre o novo QR Code aos alunos.'
              : null;
        }
        notifyListeners();
      } else if (next.isEmpty && _warning == null) {
        _warning = 'Nenhuma rede local encontrada. Conecte o computador ao Wi-Fi ou Ethernet.';
        notifyListeners();
      }
    } catch (error) {
      _warning = 'Não foi possível consultar a rede: $error';
      notifyListeners();
    } finally {
      _refreshing = false;
    }
  }

  @override
  void selectAddress(String value) {
    if (_addresses.any((a) => a.address == value)) {
      _address = value;
      _warning = null;
      notifyListeners();
    }
  }

  @override
  AsyncResult<Unit> start() async {
    try {
      await refreshAddresses();
      if (_address == null) {
        return const Failure(
          AppException('Conecte-se a uma rede local antes de compartilhar.'),
        );
      }
      await _server.start();
      return const Success(unit);
    } on Exception catch (error, stack) {
      return Failure(
        AppException(
          'Não foi possível iniciar o site. Confira a disponibilidade das portas 8080 a 8089. $error',
          error,
          stack,
        ),
      );
    }
  }

  @override
  AsyncResult<Unit> stop() async {
    try {
      await _server.stop();
      return const Success(unit);
    } on Exception catch (error) {
      return Failure(error);
    }
  }

  @override
  Future<void> close() async {
    _timer?.cancel();
    _server.removeListener(notifyListeners);
    await _server.stop();
    _server.dispose();
    dispose();
  }
}

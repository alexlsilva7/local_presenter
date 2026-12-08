import 'package:flutter/foundation.dart';
import 'package:result_dart/result_dart.dart';

import '../../../domain/entities/presentation.dart';

abstract interface class SharingRepository implements Listenable {
  bool get isRunning;
  int get connections;
  int get port;
  List<NetworkAddress> get addresses;
  String? get address;
  String? get url;
  String? get warning;
  Future<void> refreshAddresses();
  void selectAddress(String value);
  AsyncResult<Unit> start();
  AsyncResult<Unit> stop();
  Future<void> close();
}

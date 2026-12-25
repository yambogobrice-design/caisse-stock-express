import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

/// Indique si l'appareil dispose d'une connexion réseau.
abstract class ConnectivityService {
  Future<bool> isOnline();
  Stream<bool> get onStatusChange;
}

class PluginConnectivityService implements ConnectivityService {
  final Connectivity _connectivity;

  PluginConnectivityService([Connectivity? connectivity])
      : _connectivity = connectivity ?? Connectivity();

  bool _hasNetwork(List<ConnectivityResult> results) =>
      results.any((result) => result != ConnectivityResult.none);

  @override
  Future<bool> isOnline() async {
    try {
      return _hasNetwork(await _connectivity.checkConnectivity());
    } catch (_) {
      return false;
    }
  }

  @override
  Stream<bool> get onStatusChange =>
      _connectivity.onConnectivityChanged.map(_hasNetwork).distinct();
}

/// Utilisé dans les tests ou lorsque la connectivité est simulée.
class FixedConnectivityService implements ConnectivityService {
  final StreamController<bool> _controller = StreamController<bool>.broadcast();
  bool _online;

  FixedConnectivityService({this._online = true});

  @override
  Future<bool> isOnline() async => _online;

  @override
  Stream<bool> get onStatusChange => _controller.stream;

  void setOnline(bool value) {
    _online = value;
    _controller.add(value);
  }

  void dispose() => _controller.close();
}

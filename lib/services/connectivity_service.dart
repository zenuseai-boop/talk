import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import '../config.dart';
import 'profile_store.dart';

/// Detects *real* internet loss (not only "Wi-Fi connected") and exposes
/// [online]. SMS mode is OPTIONAL: it is only used when the user filled in
/// their phone + gateway number. Without it, offline messages are simply
/// queued by Firestore and sent when the internet comes back.
class ConnectivityService extends ChangeNotifier {
  ConnectivityService._();
  static final ConnectivityService instance = ConnectivityService._();

  bool _online = true;
  int _fails = 0;
  Timer? _timer;
  StreamSubscription? _sub;

  bool get online => _online;

  /// Internet is down AND SMS backup is set up AND auto switching is on.
  bool get smsMode =>
      !_online && ProfileStore.profile.smsAutoSwitch && ProfileStore.profile.smsConfigured;

  /// Internet is down and there is no SMS backup: messages wait in the queue.
  bool get queueMode => !_online && !smsMode;

  void start() {
    _sub ??= Connectivity().onConnectivityChanged.listen((_) => probe());
    _timer ??= Timer.periodic(AppConfig.netProbeEvery, (_) => probe());
    probe();
  }

  Future<bool> _reach(String host, int port) async {
    try {
      final s = await Socket.connect(host, port, timeout: const Duration(seconds: 3));
      s.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> probe() async {
    final ok = await _reach('1.1.1.1', 443) || await _reach('8.8.8.8', 53);
    if (ok) {
      _fails = 0;
      _set(true);
    } else {
      _fails++;
      if (_fails >= AppConfig.netFailuresToSwitch) _set(false);
    }
  }

  void _set(bool v) {
    if (v == _online) return;
    _online = v;
    notifyListeners();
  }

  void refreshSettings() => notifyListeners();
}

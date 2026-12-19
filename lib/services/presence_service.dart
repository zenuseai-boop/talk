import 'dart:async';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import '../config.dart';
import 'connectivity_service.dart';
import 'profile_store.dart';

class PartnerStatus {
  final bool online;
  final DateTime? lastSeen;
  final String? platform;
  const PartnerStatus(this.online, this.lastSeen, this.platform);
}

/// Publishes "I am here" heartbeats + FCM token to users/{myPhone} and
/// watches the partner's document.
class PresenceService {
  PresenceService._();
  static final PresenceService instance = PresenceService._();

  Timer? _timer;
  bool _foreground = true;
  bool _started = false;

  DocumentReference<Map<String, dynamic>> get _me => FirebaseFirestore.instance
      .collection('users')
      .doc(ProfileStore.profile.myPhone);

  Future<void> start() async {
    if (_started || !ProfileStore.profile.isComplete) return;
    _started = true;
    ConnectivityService.instance.addListener(_onNet);
    FirebaseMessaging.instance.onTokenRefresh.listen((t) => _beat(token: t));
    _timer?.cancel();
    _timer = Timer.periodic(AppConfig.heartbeat, (_) => _beat());
    await _ensureAuth();
    try {
      await FirebaseMessaging.instance.requestPermission();
    } catch (_) {}
    await _beat();
  }

  void _onNet() {
    if (ConnectivityService.instance.online) _beat();
  }

  Future<void> _ensureAuth() async {
    if (FirebaseAuth.instance.currentUser != null) return;
    try {
      await FirebaseAuth.instance.signInAnonymously();
    } catch (_) {}
  }

  void setForeground(bool fg) {
    _foreground = fg;
    _beat();
  }

  Future<void> _beat({String? token}) async {
    if (!ConnectivityService.instance.online) return;
    final p = ProfileStore.profile;
    if (!p.isComplete) return;
    await _ensureAuth();
    try {
      token ??= await FirebaseMessaging.instance.getToken();
      await _me.set({
        'phone': p.myPhone,
        'name': p.myName,
        'platform': Platform.isIOS ? 'ios' : 'android',
        'fcmToken': token,
        'state': _foreground ? 'online' : 'background',
        'lastSeen': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  Stream<PartnerStatus> watchPartner() {
    final p = ProfileStore.profile;
    return FirebaseFirestore.instance.collection('users').doc(p.partnerPhone).snapshots().map((s) {
      final d = s.data();
      if (d == null) return const PartnerStatus(false, null, null);
      final ts = (d['lastSeen'] as Timestamp?)?.toDate();
      final fresh = ts != null && DateTime.now().difference(ts) < AppConfig.onlineWindow;
      return PartnerStatus(d['state'] == 'online' && fresh, ts, d['platform'] as String?);
    });
  }
}

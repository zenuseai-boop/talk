import 'dart:async';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import '../config.dart';
import 'account_service.dart';
import 'connectivity_service.dart';
import 'profile_store.dart';

class UserStatus {
  final bool online;
  final DateTime? lastSeen;
  final String? name;
  final String? avatar;
  const UserStatus(this.online, this.lastSeen, {this.name, this.avatar});
}

/// Publishes "I am here" heartbeats to users/{uid} (public) and the FCM token
/// + optional phone to private/{uid}, and watches friends' status.
class PresenceService {
  PresenceService._();
  static final PresenceService instance = PresenceService._();

  Timer? _timer;
  bool _foreground = true;
  bool _started = false;
  bool _tokenSent = false;

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  Future<void> start() async {
    if (_started || !ProfileStore.profile.isComplete) return;
    _started = true;
    ConnectivityService.instance.addListener(_onNet);
    FirebaseMessaging.instance.onTokenRefresh.listen((t) => _beat(token: t));
    _timer = Timer.periodic(AppConfig.heartbeat, (_) => _beat());
    try {
      await FirebaseMessaging.instance.requestPermission();
    } catch (_) {}
    await _beat();
  }

  void _onNet() {
    if (ConnectivityService.instance.online) _beat();
  }

  void setForeground(bool fg) {
    _foreground = fg;
    _beat();
  }

  Future<void> _beat({String? token}) async {
    if (!ConnectivityService.instance.online) return;
    final p = ProfileStore.profile;
    if (!p.isComplete) return;
    try {
      await AccountService.ensureAuth();
      await _db.collection('users').doc(p.uid).set({
        'uid': p.uid,
        'username': p.username,
        'name': p.myName,
        'avatar': p.myAvatar,
        'state': _foreground ? 'online' : 'background',
        'lastSeen': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      // token + phone change rarely -> not on every heartbeat
      if (token != null || !_tokenSent) {
        token ??= await FirebaseMessaging.instance.getToken();
        await _db.collection('private').doc(p.uid).set({
          'platform': Platform.isIOS ? 'ios' : 'android',
          'fcmToken': token,
          if (p.myPhone.isNotEmpty) 'phone': p.myPhone,
        }, SetOptions(merge: true));
        _tokenSent = true;
      }
    } catch (_) {}
  }

  Stream<UserStatus> watchUser(String uid) {
    return _db.collection('users').doc(uid).snapshots().map((s) {
      final d = s.data();
      if (d == null) return const UserStatus(false, null);
      final ts = (d['lastSeen'] as Timestamp?)?.toDate();
      final fresh = ts != null && DateTime.now().difference(ts) < AppConfig.onlineWindow;
      return UserStatus(d['state'] == 'online' && fresh, ts, name: d['name'] as String?, avatar: d['avatar'] as String?);
    });
  }
}

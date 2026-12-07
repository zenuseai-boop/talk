import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'friends_service.dart';
import 'profile_store.dart';

/// Username accounts (Telegram style). Identity = anonymous Firebase uid +
/// a unique username. The phone number is optional and only used by the
/// SMS backup.
class AccountService {
  static FirebaseFirestore get _db => FirebaseFirestore.instance;
  static final _nameRe = RegExp(r'^[a-z][a-z0-9_]{2,23}$');

  static bool validUsername(String u) => _nameRe.hasMatch(u);
  static String clean(String s) => s.trim().toLowerCase().replaceAll('@', '');

  /// QR content is "mochi://u/<username>"; a bare username works too.
  static String? parseQr(String raw) {
    var s = raw.trim();
    if (s.startsWith('mochi://u/')) s = s.substring('mochi://u/'.length);
    s = clean(s);
    return validUsername(s) ? s : null;
  }

  static String qrData(String username) => 'mochi://u/$username';

  static Future<String> ensureAuth() async {
    final a = FirebaseAuth.instance;
    if (a.currentUser == null) await a.signInAnonymously();
    return a.currentUser!.uid;
  }

  static Future<bool> isFree(String username) async {
    final uid = await ensureAuth();
    final s = await _db.collection('usernames').doc(username).get();
    return !s.exists || s.data()?['uid'] == uid;
  }

  /// Returns null on success, otherwise an error message.
  static Future<String?> register({
    required String username,
    required String name,
    required String avatar,
    String phone = '',
    String gateway = '',
  }) async {
    try {
      final uid = await ensureAuth();
      final uref = _db.collection('usernames').doc(username);
      final existing = await uref.get();
      if (existing.exists && existing.data()?['uid'] != uid) {
        return 'That username is taken. Try another one.';
      }
      final b = _db.batch();
      if (!existing.exists) {
        b.set(uref, {'uid': uid, 'createdAt': FieldValue.serverTimestamp()});
      }
      b.set(_db.collection('users').doc(uid), {
        'uid': uid,
        'username': username,
        'name': name,
        'avatar': avatar,
        'state': 'online',
        'lastSeen': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      b.set(_db.collection('private').doc(uid), {
        'platform': Platform.isIOS ? 'ios' : 'android',
        if (phone.isNotEmpty) 'phone': phone,
      }, SetOptions(merge: true));
      await b.commit().timeout(const Duration(seconds: 15));

      final p = ProfileStore.profile
        ..uid = uid
        ..username = username
        ..myName = name
        ..myAvatar = avatar
        ..myPhone = phone
        ..gatewayPhone = gateway;
      await ProfileStore.save();
      assert(p.isComplete);
      return null;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') return 'That username is taken. Try another one.';
      return e.message ?? e.code;
    } catch (e) {
      return 'No internet? Registration needs a connection once. ($e)';
    }
  }

  /// Push name / avatar / phone changes to the server and to every friend's copy.
  static Future<void> syncProfile() async {
    final p = ProfileStore.profile;
    if (p.uid.isEmpty) return;
    try {
      final b = _db.batch();
      b.set(_db.collection('users').doc(p.uid), {'name': p.myName, 'avatar': p.myAvatar}, SetOptions(merge: true));
      b.set(_db.collection('private').doc(p.uid),
          {'phone': p.myPhone.isEmpty ? FieldValue.delete() : p.myPhone}, SetOptions(merge: true));
      for (final f in FriendsService.friends.value) {
        b.set(_db.collection('users').doc(f.uid).collection('friends').doc(p.uid),
            {'name': p.myName, 'avatar': p.myAvatar}, SetOptions(merge: true));
      }
      await b.commit();
    } catch (_) {}
  }
}

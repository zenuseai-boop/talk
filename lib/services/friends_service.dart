import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/message.dart';
import 'account_service.dart';
import 'profile_store.dart';

class Person {
  final String uid;
  final String username;
  final String name;
  final String avatar;
  const Person({required this.uid, required this.username, required this.name, required this.avatar});

  factory Person.fromMap(Map<String, dynamic> d) => Person(
        uid: (d['uid'] ?? '') as String,
        username: (d['username'] ?? '') as String,
        name: ((d['name'] ?? '') as String).isEmpty ? (d['username'] ?? '') as String : d['name'] as String,
        avatar: (d['avatar'] ?? 'blue') as String,
      );

  Map<String, dynamic> toMap() => {'uid': uid, 'username': username, 'name': name, 'avatar': avatar};

  String get chatId => chatIdFor(ProfileStore.profile.uid, uid);
}

/// Friends list (users/{me}/friends). One listener for the whole app.
class FriendsService {
  static final ValueNotifier<List<Person>> friends = ValueNotifier<List<Person>>([]);
  static StreamSubscription? _sub;
  static FirebaseFirestore get _db => FirebaseFirestore.instance;

  static void start() {
    final uid = ProfileStore.profile.uid;
    if (_sub != null || uid.isEmpty) return;
    _sub = _db.collection('users').doc(uid).collection('friends').snapshots().listen((s) {
      final l = s.docs.map((d) => Person.fromMap(d.data())).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      friends.value = l;
    }, onError: (_) {
      _sub?.cancel();
      _sub = null;
      Future.delayed(const Duration(seconds: 5), start);
    });
  }

  static Person? byUid(String uid) {
    for (final f in friends.value) {
      if (f.uid == uid) return f;
    }
    return null;
  }

  static bool isFriend(String uid) => byUid(uid) != null;

  /// Finds a user by username. Returns null when nobody has it.
  static Future<Person?> lookup(String username) async {
    final u = AccountService.clean(username);
    if (!AccountService.validUsername(u)) return null;
    await AccountService.ensureAuth();
    final s = await _db.collection('usernames').doc(u).get();
    if (!s.exists) return null;
    final uid = s.data()!['uid'] as String;
    final d = await _db.collection('users').doc(uid).get();
    if (!d.exists) return null;
    return Person.fromMap(d.data()!);
  }

  /// Instant two-way add (like Telegram contacts): both lists get the other person.
  static Future<void> add(Person p) async {
    final me = ProfileStore.profile;
    if (p.uid == me.uid) return;
    final b = _db.batch();
    b.set(_db.collection('users').doc(me.uid).collection('friends').doc(p.uid),
        {...p.toMap(), 'addedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));
    b.set(_db.collection('users').doc(p.uid).collection('friends').doc(me.uid), {
      'uid': me.uid,
      'username': me.username,
      'name': me.myName,
      'avatar': me.myAvatar,
      'addedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await b.commit().timeout(const Duration(seconds: 15));
  }

  static Future<void> remove(Person p) async {
    await _db.collection('users').doc(ProfileStore.profile.uid).collection('friends').doc(p.uid).delete();
  }
}

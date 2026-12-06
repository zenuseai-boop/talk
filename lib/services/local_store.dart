import 'dart:async';
import 'dart:convert';
import '../config.dart';
import '../models/message.dart';
import 'profile_store.dart';

/// Messages that exist only on this device (received/sent by SMS while the
/// internet was down). They are merged with Firestore by message id and
/// removed once Firestore contains the same id.
class LocalStore {
  static final _changes = StreamController<String>.broadcast();
  static Stream<String> get changes => _changes.stream;

  static String _key(String chatId) => 'local_$chatId';

  static List<ChatMessage> read(String chatId) {
    final raw = ProfileStore.prefs.getString(_key(chatId));
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => ChatMessage.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _write(String chatId, List<ChatMessage> l) async {
    l.sort((a, b) => a.ts.compareTo(b.ts));
    final cut = l.length > AppConfig.localCap ? l.sublist(l.length - AppConfig.localCap) : l;
    await ProfileStore.prefs.setString(_key(chatId), jsonEncode(cut.map((m) => m.toJson()).toList()));
    _changes.add(chatId);
  }

  static Future<void> upsert(ChatMessage m) async {
    final l = read(m.chatId);
    final i = l.indexWhere((x) => x.id == m.id);
    if (i >= 0) {
      l[i] = m;
    } else {
      l.add(m);
    }
    await _write(m.chatId, l);
  }

  static Future<void> removeIds(String chatId, Iterable<String> ids) async {
    final s = ids.toSet();
    if (s.isEmpty) return;
    final l = read(chatId);
    final n = l.where((m) => !s.contains(m.id)).toList();
    if (n.length != l.length) await _write(chatId, n);
  }
}

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import '../models/message.dart';
import 'connectivity_service.dart';
import 'friends_service.dart';
import 'local_store.dart';
import 'profile_store.dart';
import 'sms_bridge.dart';
import 'sms_codec.dart';

class SendResult {
  final bool ok;
  final String? error;
  const SendResult.ok() : ok = true, error = null;
  const SendResult.fail(this.error) : ok = false;
}

/// One thing the user picked in the media picker, ready to upload.
class OutgoingMedia {
  final MsgType type;
  final String name;
  final File? file; // uploaded as-is (videos, documents)
  final Uint8List? bytes; // uploaded instead of [file] (compressed photos)
  final Uint8List? thumb; // small jpeg preview
  final int size;
  final double? ar;
  const OutgoingMedia({
    required this.type,
    required this.name,
    this.file,
    this.bytes,
    this.thumb,
    required this.size,
    this.ar,
  });
}

/// Last-message summary of one chat (doc chats/{chatId}).
class ChatSummary {
  final String chatId;
  final String otherUid;
  final String lastText;
  final MsgType lastType;
  final int lastTs;
  final String lastFrom;
  final int unread;
  const ChatSummary({
    required this.chatId,
    required this.otherUid,
    required this.lastText,
    required this.lastType,
    required this.lastTs,
    required this.lastFrom,
    required this.unread,
  });

  String get preview => previewOf(lastType, lastText);
}

class ChatRepository {
  ChatRepository._();
  static final ChatRepository instance = ChatRepository._();

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  Profile get me => ProfileStore.profile;

  final _pending = <String>{};
  StreamSubscription? _smsSub;

  // uploads in progress (shown instantly as bubbles with a progress ring)
  final _uploading = <String, ChatMessage>{};
  final _uploadTick = StreamController<String>.broadcast();

  String _newId() => const Uuid().v4().replaceAll('-', '').substring(0, 10);

  CollectionReference<Map<String, dynamic>> _col(String chatId) =>
      _db.collection('chats').doc(chatId).collection('messages');
  DocumentReference<Map<String, dynamic>> _chatDoc(String chatId) => _db.collection('chats').doc(chatId);

  // ------------------------------------------------------------ summaries
  /// otherUid -> summary. One listener for the whole app.
  final ValueNotifier<Map<String, ChatSummary>> summaries = ValueNotifier({});
  StreamSubscription? _sumSub;

  void startSummaries() {
    if (_sumSub != null || me.uid.isEmpty) return;
    _sumSub = _db.collection('chats').where('members', arrayContains: me.uid).snapshots().listen((s) {
      final map = <String, ChatSummary>{};
      for (final d in s.docs) {
        final x = d.data();
        final members = List<String>.from((x['members'] ?? const []) as List);
        final other = members.firstWhere((e) => e != me.uid, orElse: () => '');
        if (other.isEmpty) continue;
        final un = (x['unread'] as Map?)?[me.uid];
        map[other] = ChatSummary(
          chatId: d.id,
          otherUid: other,
          lastText: (x['lastText'] ?? '') as String,
          lastType: MsgType.values.firstWhere((t) => t.name == x['lastType'], orElse: () => MsgType.text),
          lastTs: (x['lastTs'] as num?)?.toInt() ?? 0,
          lastFrom: (x['lastFrom'] ?? '') as String,
          unread: (un as num?)?.toInt() ?? 0,
        );
      }
      summaries.value = map;
    }, onError: (_) {
      _sumSub?.cancel();
      _sumSub = null;
      Future.delayed(const Duration(seconds: 5), startSummaries);
    });
  }

  void markRead(String chatId) {
    _chatDoc(chatId).update({'unread.${me.uid}': 0}).catchError((_) {});
  }

  Map<String, dynamic> _summaryData(ChatMessage m, String otherUid) => {
        'members': [me.uid, otherUid],
        'lastText': m.text,
        'lastType': m.type.name,
        'lastTs': m.ts,
        'lastFrom': me.uid,
        'unread': {otherUid: FieldValue.increment(1)},
      };

  // ---------------------------------------------------------------- stream
  Stream<List<ChatMessage>> watch(String chatId, {int limit = 100}) {
    late StreamController<List<ChatMessage>> c;
    StreamSubscription? remoteSub, localSub, upSub;
    var remote = <ChatMessage>[];

    void emit() {
      final map = <String, ChatMessage>{};
      for (final m in LocalStore.read(chatId)) {
        map[m.id] = m;
      }
      final remoteIds = remote.map((e) => e.id).toList();
      _uploading.removeWhere((id, _) => remoteIds.contains(id));
      for (final m in _uploading.values) {
        if (m.chatId == chatId) map[m.id] = m;
      }
      for (final m in remote) {
        map[m.id] = m;
      }
      final l = map.values.toList()..sort((a, b) => a.ts.compareTo(b.ts));
      if (!c.isClosed) c.add(l);
      if (remoteIds.isNotEmpty) LocalStore.removeIds(chatId, remoteIds);
    }

    c = StreamController<List<ChatMessage>>(
      onListen: () {
        emit();
        remoteSub = _col(chatId)
            .orderBy('ts')
            .limitToLast(limit)
            .snapshots(includeMetadataChanges: true)
            .listen((s) {
          _pending
            ..clear()
            ..addAll(s.docs.where((d) => d.metadata.hasPendingWrites).map((d) => d.id));
          remote = s.docs.map((d) {
            final m = ChatMessage.fromFirestore(d.data());
            return d.metadata.hasPendingWrites ? m.copyWith(status: MsgStatus.sending) : m;
          }).toList();
          emit();
          _ackDelivered(s.docs);
        }, onError: (_) {});
        localSub = LocalStore.changes.where((id) => id == chatId).listen((_) => emit());
        upSub = _uploadTick.stream.where((id) => id == chatId).listen((_) => emit());
      },
      onCancel: () {
        remoteSub?.cancel();
        localSub?.cancel();
        upSub?.cancel();
      },
    );
    return c.stream;
  }

  void _ackDelivered(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
    if (!ConnectivityService.instance.online) return;
    for (final d in docs) {
      final x = d.data();
      if (x['to'] == me.uid && x['deliveredAt'] == null && !d.metadata.hasPendingWrites) {
        d.reference.update({'deliveredAt': FieldValue.serverTimestamp()}).catchError((_) {});
      }
    }
  }

  // ------------------------------------------------------------------ send
  Future<SendResult> sendText(Person to, String text) async {
    text = text.trim();
    if (text.isEmpty) return const SendResult.ok();
    final id = _newId();
    final chatId = to.chatId;
    final conn = ConnectivityService.instance;
    final msg = ChatMessage(
      id: id,
      chatId: chatId,
      from: me.uid,
      to: to.uid,
      text: text,
      ts: DateTime.now().millisecondsSinceEpoch,
    );

    if (!conn.smsMode) {
      // Firestore queues this write offline and sends it when internet returns.
      final b = _db.batch();
      b.set(_col(chatId).doc(id), msg.toFirestore());
      b.set(_chatDoc(chatId), _summaryData(msg, to.uid), SetOptions(merge: true));
      b.commit().catchError((_) {});
      // Internet died just now and SMS backup exists -> fall back with the same id.
      if (Platform.isAndroid && me.smsConfigured) {
        Future.delayed(const Duration(seconds: 12), () {
          if (_pending.contains(id)) _viaAndroidSms(msg);
        });
      }
      return const SendResult.ok();
    }

    if (Platform.isAndroid) return _viaAndroidSms(msg);
    return _viaIosComposer(msg);
  }

  Future<SendResult> _viaAndroidSms(ChatMessage m) async {
    if (!await SmsBridge.ensurePermissions()) {
      return const SendResult.fail('SMS permission is required for offline mode.');
    }
    try {
      await SmsBridge.send(me.gatewayPhone, SmsCodec.encodeOut(m.id, m.to, m.text));
      await LocalStore.upsert(m.copyWith(status: MsgStatus.smsSent, local: true).asSms());
      return const SendResult.ok();
    } catch (e) {
      return SendResult.fail('SMS failed: $e');
    }
  }

  Future<SendResult> _viaIosComposer(ChatMessage m) async {
    await LocalStore.upsert(m.copyWith(status: MsgStatus.smsPending, local: true).asSms());
    final ok = await SmsBridge.openComposer(me.gatewayPhone, SmsCodec.encodeOut(m.id, m.to, m.text));
    return ok ? const SendResult.ok() : const SendResult.fail('Could not open the SMS composer.');
  }

  // ----------------------------------------------------------------- media
  Future<SendResult> sendMedia(Person to, List<OutgoingMedia> items) async {
    if (!ConnectivityService.instance.online) {
      return const SendResult.fail('Photos / videos / files need internet.');
    }
    final chatId = to.chatId;
    final now = DateTime.now().millisecondsSinceEpoch;
    // 1) show every bubble immediately
    final ids = <String>[];
    for (var i = 0; i < items.length; i++) {
      final it = items[i];
      final id = _newId();
      ids.add(id);
      _uploading[id] = ChatMessage(
        id: id,
        chatId: chatId,
        from: me.uid,
        to: to.uid,
        text: it.name,
        type: it.type,
        size: it.size,
        ar: it.ar,
        ts: now + i,
        status: MsgStatus.sending,
        local: true,
        previewBytes: it.thumb ?? (it.type == MsgType.image ? it.bytes : null),
        progress: 0.02,
      );
    }
    _uploadTick.add(chatId);

    // 2) upload one by one
    String? err;
    for (var i = 0; i < items.length; i++) {
      try {
        await _uploadOne(to, items[i], ids[i], now + i);
      } catch (e) {
        _uploading.remove(ids[i]);
        _uploadTick.add(chatId);
        err = 'Upload failed: $e';
      }
    }
    return err == null ? const SendResult.ok() : SendResult.fail(err);
  }

  Future<void> _uploadOne(Person to, OutgoingMedia it, String id, int ts) async {
    final chatId = to.chatId;
    final safe = it.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final ref = FirebaseStorage.instance.ref('chats/$chatId/$id-$safe');
    final task = it.bytes != null
        ? ref.putData(it.bytes!, SettableMetadata(contentType: it.type == MsgType.image ? 'image/jpeg' : null))
        : ref.putFile(it.file!);

    var last = 0;
    final sub = task.snapshotEvents.listen((s) {
      final now = DateTime.now().millisecondsSinceEpoch;
      if (s.totalBytes > 0 && now - last > 150) {
        last = now;
        final cur = _uploading[id];
        if (cur != null) {
          _uploading[id] = cur.copyWith(progress: (s.bytesTransferred / s.totalBytes * 0.95).clamp(0.02, 0.95));
          _uploadTick.add(chatId);
        }
      }
    });
    await task;
    await sub.cancel();
    final url = await ref.getDownloadURL();

    String? thumbUrl;
    if (it.thumb != null && it.type != MsgType.file) {
      final tr = FirebaseStorage.instance.ref('chats/$chatId/$id-thumb.jpg');
      await tr.putData(it.thumb!, SettableMetadata(contentType: 'image/jpeg'));
      thumbUrl = await tr.getDownloadURL();
    }

    final msg = ChatMessage(
      id: id,
      chatId: chatId,
      from: me.uid,
      to: to.uid,
      text: it.name,
      type: it.type,
      mediaUrl: url,
      thumbUrl: thumbUrl,
      size: it.size,
      ar: it.ar,
      ts: ts,
    );
    final b = _db.batch();
    b.set(_col(chatId).doc(id), msg.toFirestore());
    b.set(_chatDoc(chatId), _summaryData(msg, to.uid), SetOptions(merge: true));
    b.commit().catchError((_) {});
    // the bubble stays (progress ~100%) until the Firestore snapshot contains this id
    final cur = _uploading[id];
    if (cur != null) {
      _uploading[id] = cur.copyWith(progress: 0.99);
      _uploadTick.add(chatId);
    }
  }

  // ------------------------------------------------------------- SMS inbox
  Future<void> _ingestSms(Map<String, dynamic> e) async {
    final from = (e['from'] ?? '') as String; // sender uid (see SmsCodec)
    if (!me.isComplete || from.isEmpty) return;
    final m = ChatMessage(
      id: e['id'] as String,
      chatId: chatIdFor(me.uid, from),
      from: from,
      to: me.uid,
      text: e['text'] as String,
      ts: (e['ts'] as num).toInt(),
      via: 'sms',
      status: MsgStatus.delivered,
      local: true,
    );
    await LocalStore.upsert(m);
  }

  Future<void> drainSmsInbox() async {
    for (final e in await SmsBridge.drainInbox()) {
      await _ingestSms(e);
    }
  }

  void startSmsListener() {
    _smsSub ??= SmsBridge.incoming.listen(_ingestSms, onError: (_) {});
    drainSmsInbox();
  }

  // ----------------------------------------------------------------- media
  /// Client-side filter: avoids a composite Firestore index.
  Stream<List<ChatMessage>> watchMedia(String chatId) => _col(chatId)
      .orderBy('ts', descending: true)
      .limit(300)
      .snapshots()
      .map((s) => s.docs
          .map((d) => ChatMessage.fromFirestore(d.data()))
          .where((m) => m.type != MsgType.text)
          .toList());
}

extension on ChatMessage {
  ChatMessage asSms() => ChatMessage(
        id: id,
        chatId: chatId,
        from: from,
        to: to,
        text: text,
        type: type,
        ts: ts,
        via: 'sms',
        status: status,
        local: true,
      );
}

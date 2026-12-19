import 'dart:async';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:uuid/uuid.dart';
import '../models/message.dart';
import 'connectivity_service.dart';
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

class ChatRepository {
  ChatRepository._();
  static final ChatRepository instance = ChatRepository._();

  final _pending = <String>{};
  StreamSubscription? _smsSub;

  Profile get me => ProfileStore.profile;
  String get chatId => chatIdFor(me.myPhone, me.partnerPhone);

  CollectionReference<Map<String, dynamic>> get _col =>
      FirebaseFirestore.instance.collection('chats').doc(chatId).collection('messages');

  String _newId() => const Uuid().v4().replaceAll('-', '').substring(0, 10);

  // ---------------------------------------------------------------- stream
  Stream<List<ChatMessage>> watch() {
    late StreamController<List<ChatMessage>> c;
    StreamSubscription? remoteSub, localSub;
    var remote = <ChatMessage>[];

    void emit() {
      final map = <String, ChatMessage>{};
      for (final m in LocalStore.read(chatId)) {
        map[m.id] = m;
      }
      final remoteIds = remote.map((e) => e.id).toList();
      for (final m in remote) {
        map[m.id] = m;
      }
      final l = map.values.toList()..sort((a, b) => a.ts.compareTo(b.ts));
      if (!c.isClosed) c.add(l);
      LocalStore.removeIds(chatId, remoteIds);
    }

    c = StreamController<List<ChatMessage>>(
      onListen: () {
        emit();
        remoteSub = _col
            .orderBy('ts')
            .limitToLast(400)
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
      },
      onCancel: () {
        remoteSub?.cancel();
        localSub?.cancel();
      },
    );
    return c.stream;
  }

  void _ackDelivered(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
    if (!ConnectivityService.instance.online) return;
    for (final d in docs) {
      final x = d.data();
      if (x['to'] == me.myPhone && x['deliveredAt'] == null && !d.metadata.hasPendingWrites) {
        d.reference.update({'deliveredAt': FieldValue.serverTimestamp()}).catchError((_) {});
      }
    }
  }

  // ------------------------------------------------------------------ send
  Future<SendResult> sendText(String text) async {
    text = text.trim();
    if (text.isEmpty) return const SendResult.ok();
    final id = _newId();
    final conn = ConnectivityService.instance;
    final msg = ChatMessage(
      id: id,
      chatId: chatId,
      fromPhone: me.myPhone,
      toPhone: me.partnerPhone,
      text: text,
      ts: DateTime.now().millisecondsSinceEpoch,
    );

    if (!conn.smsMode) {
      _col.doc(id).set(msg.toFirestore()).catchError((_) {});
      // If the write is still queued after a while (internet died just now),
      // fall back to SMS on Android with the same id (receiver dedupes by id).
      Future.delayed(const Duration(seconds: 12), () {
        if (Platform.isAndroid && _pending.contains(id) && me.gatewayPhone.isNotEmpty) {
          _viaAndroidSms(msg);
        }
      });
      return const SendResult.ok();
    }

    if (me.gatewayPhone.isEmpty) {
      return const SendResult.fail('Set the SMS gateway number in Settings first.');
    }
    if (Platform.isAndroid) return _viaAndroidSms(msg);
    return _viaIosComposer(msg);
  }

  Future<SendResult> _viaAndroidSms(ChatMessage m) async {
    if (!await SmsBridge.ensurePermissions()) {
      return const SendResult.fail('SMS permission is required for offline mode.');
    }
    try {
      await SmsBridge.send(me.gatewayPhone, SmsCodec.encodeOut(m.id, m.toPhone, m.text));
      await LocalStore.upsert(m.copyWith(status: MsgStatus.smsSent, local: true).asSms());
      return const SendResult.ok();
    } catch (e) {
      return SendResult.fail('SMS failed: $e');
    }
  }

  Future<SendResult> _viaIosComposer(ChatMessage m) async {
    await LocalStore.upsert(m.copyWith(status: MsgStatus.smsPending, local: true).asSms());
    final ok = await SmsBridge.openComposer(
        me.gatewayPhone, SmsCodec.encodeOut(m.id, m.toPhone, m.text));
    return ok ? const SendResult.ok() : const SendResult.fail('Could not open the SMS composer.');
  }

  Future<SendResult> sendMedia(File file, MsgType type) async {
    if (!ConnectivityService.instance.online) {
      return const SendResult.fail('Photos / files need internet (SMS mode is text only).');
    }
    final id = _newId();
    final name = file.path.split(Platform.pathSeparator).last;
    try {
      final ref = FirebaseStorage.instance.ref('chats/$chatId/$id-$name');
      await ref.putFile(file);
      final url = await ref.getDownloadURL();
      final msg = ChatMessage(
        id: id,
        chatId: chatId,
        fromPhone: me.myPhone,
        toPhone: me.partnerPhone,
        text: name,
        type: type,
        mediaUrl: url,
        size: await file.length(),
        ts: DateTime.now().millisecondsSinceEpoch,
      );
      await _col.doc(id).set(msg.toFirestore());
      return const SendResult.ok();
    } catch (e) {
      return SendResult.fail('Upload failed: $e');
    }
  }

  // ------------------------------------------------------------- SMS inbox
  Future<void> _ingestSms(Map<String, dynamic> e) async {
    if (!me.isComplete) return;
    final m = ChatMessage(
      id: e['id'] as String,
      chatId: chatId,
      fromPhone: me.partnerPhone,
      toPhone: me.myPhone,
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
  Stream<List<ChatMessage>> watchMedia() => _col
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
        fromPhone: fromPhone,
        toPhone: toPhone,
        text: text,
        type: type,
        ts: ts,
        via: 'sms',
        status: status,
        local: true,
      );
}

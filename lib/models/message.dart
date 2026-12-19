import 'package:cloud_firestore/cloud_firestore.dart';

enum MsgType { text, image, video, file }

/// sending -> sent (server has it) -> delivered (partner device acked)
/// smsPending: iOS composer opened, waiting for the user to press Send.
/// smsSent: Android handed it to the SIM / gateway.
enum MsgStatus { sending, sent, delivered, smsPending, smsSent }

class ChatMessage {
  final String id;
  final String chatId;
  final String fromPhone;
  final String toPhone;
  final String text;
  final MsgType type;
  final String? mediaUrl;
  final int? size;
  final int ts; // client millis
  final String via; // internet | sms
  final MsgStatus status;
  final bool local; // exists only on this device so far

  const ChatMessage({
    required this.id,
    required this.chatId,
    required this.fromPhone,
    required this.toPhone,
    required this.text,
    this.type = MsgType.text,
    this.mediaUrl,
    this.size,
    required this.ts,
    this.via = 'internet',
    this.status = MsgStatus.sent,
    this.local = false,
  });

  ChatMessage copyWith({MsgStatus? status, bool? local}) => ChatMessage(
        id: id,
        chatId: chatId,
        fromPhone: fromPhone,
        toPhone: toPhone,
        text: text,
        type: type,
        mediaUrl: mediaUrl,
        size: size,
        ts: ts,
        via: via,
        status: status ?? this.status,
        local: local ?? this.local,
      );

  Map<String, dynamic> toFirestore() => {
        'id': id,
        'chatId': chatId,
        'from': fromPhone,
        'to': toPhone,
        'text': text,
        'type': type.name,
        'mediaUrl': mediaUrl,
        'size': size,
        'ts': ts,
        'via': via,
        'createdAt': FieldValue.serverTimestamp(),
        'deliveredAt': null,
      };

  factory ChatMessage.fromFirestore(Map<String, dynamic> d) {
    final delivered = d['deliveredAt'] != null;
    return ChatMessage(
      id: d['id'] as String,
      chatId: (d['chatId'] ?? '') as String,
      fromPhone: d['from'] as String,
      toPhone: d['to'] as String,
      text: (d['text'] ?? '') as String,
      type: MsgType.values.firstWhere((t) => t.name == d['type'], orElse: () => MsgType.text),
      mediaUrl: d['mediaUrl'] as String?,
      size: (d['size'] as num?)?.toInt(),
      ts: (d['ts'] as num).toInt(),
      via: (d['via'] ?? 'internet') as String,
      status: delivered ? MsgStatus.delivered : MsgStatus.sent,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'chatId': chatId,
        'from': fromPhone,
        'to': toPhone,
        'text': text,
        'type': type.name,
        'mediaUrl': mediaUrl,
        'size': size,
        'ts': ts,
        'via': via,
        'status': status.name,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> d) => ChatMessage(
        id: d['id'] as String,
        chatId: (d['chatId'] ?? '') as String,
        fromPhone: d['from'] as String,
        toPhone: d['to'] as String,
        text: (d['text'] ?? '') as String,
        type: MsgType.values.firstWhere((t) => t.name == d['type'], orElse: () => MsgType.text),
        mediaUrl: d['mediaUrl'] as String?,
        size: (d['size'] as num?)?.toInt(),
        ts: (d['ts'] as num).toInt(),
        via: (d['via'] ?? 'sms') as String,
        status: MsgStatus.values.firstWhere((s) => s.name == d['status'], orElse: () => MsgStatus.smsSent),
        local: true,
      );
}

String chatIdFor(String a, String b) {
  final l = [a, b]..sort();
  return l.join('_');
}

/// Phone numbers are compared as "+digits" only.
String normPhone(String p) {
  final t = p.trim().replaceAll(RegExp(r'[^0-9+]'), '');
  return t;
}

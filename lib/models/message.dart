import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';

enum MsgType { text, image, video, file }

/// sending -> sent (server has it) -> delivered (friend's device acked)
/// smsPending: iOS composer opened, waiting for the user to press Send.
/// smsSent: Android handed it to the SIM / gateway.
enum MsgStatus { sending, sent, delivered, smsPending, smsSent }

class ChatMessage {
  final String id;
  final String chatId;
  final String from; // sender uid
  final String to; // receiver uid
  final String text;
  final MsgType type;
  final String? mediaUrl;
  final String? thumbUrl;
  final int? size;
  final double? ar; // width / height of image or video
  final int ts; // client millis
  final String via; // internet | sms
  final MsgStatus status;
  final bool local; // exists only on this device so far

  // In-memory only (upload in progress)
  final Uint8List? previewBytes;
  final double? progress;

  const ChatMessage({
    required this.id,
    required this.chatId,
    required this.from,
    required this.to,
    required this.text,
    this.type = MsgType.text,
    this.mediaUrl,
    this.thumbUrl,
    this.size,
    this.ar,
    required this.ts,
    this.via = 'internet',
    this.status = MsgStatus.sent,
    this.local = false,
    this.previewBytes,
    this.progress,
  });

  ChatMessage copyWith({MsgStatus? status, bool? local, double? progress}) => ChatMessage(
        id: id,
        chatId: chatId,
        from: from,
        to: to,
        text: text,
        type: type,
        mediaUrl: mediaUrl,
        thumbUrl: thumbUrl,
        size: size,
        ar: ar,
        ts: ts,
        via: via,
        status: status ?? this.status,
        local: local ?? this.local,
        previewBytes: previewBytes,
        progress: progress ?? this.progress,
      );

  Map<String, dynamic> toFirestore() => {
        'id': id,
        'chatId': chatId,
        'from': from,
        'to': to,
        'text': text,
        'type': type.name,
        'mediaUrl': mediaUrl,
        'thumbUrl': thumbUrl,
        'size': size,
        'ar': ar,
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
      from: (d['from'] ?? '') as String,
      to: (d['to'] ?? '') as String,
      text: (d['text'] ?? '') as String,
      type: MsgType.values.firstWhere((t) => t.name == d['type'], orElse: () => MsgType.text),
      mediaUrl: d['mediaUrl'] as String?,
      thumbUrl: d['thumbUrl'] as String?,
      size: (d['size'] as num?)?.toInt(),
      ar: (d['ar'] as num?)?.toDouble(),
      ts: (d['ts'] as num).toInt(),
      via: (d['via'] ?? 'internet') as String,
      status: delivered ? MsgStatus.delivered : MsgStatus.sent,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'chatId': chatId,
        'from': from,
        'to': to,
        'text': text,
        'type': type.name,
        'ts': ts,
        'via': via,
        'status': status.name,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> d) => ChatMessage(
        id: d['id'] as String,
        chatId: (d['chatId'] ?? '') as String,
        from: (d['from'] ?? '') as String,
        to: (d['to'] ?? '') as String,
        text: (d['text'] ?? '') as String,
        type: MsgType.values.firstWhere((t) => t.name == d['type'], orElse: () => MsgType.text),
        ts: (d['ts'] as num).toInt(),
        via: (d['via'] ?? 'sms') as String,
        status: MsgStatus.values.firstWhere((s) => s.name == d['status'], orElse: () => MsgStatus.smsSent),
        local: true,
      );
}

/// Chat id = both user ids sorted and joined by "_".
String chatIdFor(String a, String b) {
  final l = [a, b]..sort();
  return l.join('_');
}

/// Phone numbers are compared as "+digits" only.
String normPhone(String p) => p.trim().replaceAll(RegExp(r'[^0-9+]'), '');

String previewOf(MsgType t, String text) {
  switch (t) {
    case MsgType.image:
      return '\u{1F4F7} Photo';
    case MsgType.video:
      return '\u{1F3AC} Video';
    case MsgType.file:
      return '\u{1F4C4} $text';
    case MsgType.text:
      return text;
  }
}

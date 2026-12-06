import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/message.dart';
import '../theme.dart';
import 'glass.dart';
import 'mochi_avatar.dart';

String fmtTime(int ts) => DateFormat('h:mm a').format(DateTime.fromMillisecondsSinceEpoch(ts));

class ChatBubble extends StatelessWidget {
  final ChatMessage m;
  final bool mine;
  final String partnerAvatar;
  const ChatBubble({super.key, required this.m, required this.mine, required this.partnerAvatar});

  Widget _content() {
    if (m.type == MsgType.image && m.mediaUrl != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Image.network(m.mediaUrl!, width: 210, fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_rounded)),
      );
    }
    if (m.type != MsgType.text) {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(m.type == MsgType.video ? Icons.play_circle_rounded : Icons.insert_drive_file_rounded,
            color: mine ? Colors.white : C.violet),
        const SizedBox(width: 8),
        Flexible(child: Text(m.text, style: ts(16, FontWeight.w700, mine ? Colors.white : C.ink))),
      ]);
    }
    return Text(m.text, style: ts(18, FontWeight.w700, mine ? Colors.white : C.ink, h: 1.25));
  }

  Widget _ticks() {
    switch (m.status) {
      case MsgStatus.sending:
        return const Icon(Icons.access_time_rounded, size: 17, color: C.inkSoft);
      case MsgStatus.smsPending:
        return const Icon(Icons.sms_failed_outlined, size: 17, color: C.inkSoft);
      case MsgStatus.smsSent:
        return const Icon(Icons.sms_outlined, size: 17, color: C.inkSoft);
      case MsgStatus.sent:
        return const Icon(Icons.done_rounded, size: 18, color: C.inkSoft);
      case MsgStatus.delivered:
        return const Icon(Icons.done_all_rounded, size: 18, color: C.inkSoft);
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxW = MediaQuery.of(context).size.width * 0.68;
    final viaSms = m.via == 'sms';
    if (mine) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(60, 6, 14, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Row(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Padding(padding: const EdgeInsets.only(right: 6, bottom: 6), child: _ticks()),
            Container(
              constraints: BoxConstraints(maxWidth: maxW),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
              decoration: BoxDecoration(
                gradient: C.sentGradient,
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: Colors.white.withOpacity(0.45)),
                boxShadow: const [BoxShadow(color: Color(0x447B4DFF), blurRadius: 14, offset: Offset(0, 6))],
              ),
              child: _content(),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 4, right: 4),
            child: Text('${viaSms ? 'SMS · ' : ''}${fmtTime(m.ts)}', style: ts(12.5, FontWeight.w600, C.inkSoft)),
          ),
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 60, 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        MochiAvatar(kind: partnerAvatar, size: 40),
        const SizedBox(width: 10),
        Flexible(
          child: Glass(
            radius: 26,
            fill: const Color(0x80FFFFFF),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxW),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                _content(),
                const SizedBox(height: 4),
                Text('${viaSms ? 'SMS · ' : ''}${fmtTime(m.ts)}', style: ts(12.5, FontWeight.w600, C.inkSoft)),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

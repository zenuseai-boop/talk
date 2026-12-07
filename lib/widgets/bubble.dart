import 'dart:math' as math;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/message.dart';
import '../theme.dart';
import 'glass.dart';
import 'mochi_emoji.dart';
import 'mochi_avatar.dart';
import 'mochi_motion.dart';

String fmtTime(int ts) => DateFormat('h:mm a').format(DateTime.fromMillisecondsSinceEpoch(ts));

String fmtSize(int? b) {
  if (b == null) return '';
  if (b >= 1024 * 1024) return '${(b / 1048576).toStringAsFixed(1)} MB';
  return '${(b / 1024).round()} KB';
}

/// No BackdropFilter here on purpose (hundreds of bubbles = lag).
class ChatBubble extends StatelessWidget {
  final ChatMessage m;
  final bool mine;
  final String avatar;
  final bool animate;
  const ChatBubble({super.key, required this.m, required this.mine, required this.avatar, this.animate = false});

  bool get _isMedia => m.type == MsgType.image || m.type == MsgType.video;
  bool get _jumbo => m.type == MsgType.text && MochiEmojis.isOnlyEmoji(m.text);

  void _open(BuildContext context) {
    if (m.progress != null || m.mediaUrl == null) return;
    if (m.type == MsgType.image) {
      Navigator.of(context).push(MochiPageRoute(builder: (_) => ImageViewerScreen(url: m.mediaUrl!)));
    } else {
      launchUrl(Uri.parse(m.mediaUrl!), mode: LaunchMode.externalApplication);
    }
  }

  Widget _mediaContent(BuildContext context, double maxW) {
    final ar = (m.ar ?? 1.0).clamp(0.6, 1.7).toDouble();
    final w = math.min(maxW, 230.0);
    final isVideo = m.type == MsgType.video;
    Widget img;
    if (m.previewBytes != null) {
      img = Image.memory(m.previewBytes!, fit: BoxFit.cover, gaplessPlayback: true);
    } else {
      final url = isVideo ? m.thumbUrl : (m.thumbUrl ?? m.mediaUrl);
      img = url == null
          ? const DecoratedBox(
              decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [Color(0xFFB9A4FF), Color(0xFFFFC2F0)], begin: Alignment.topLeft, end: Alignment.bottomRight)))
          : CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              memCacheWidth: 600,
              fadeInDuration: const Duration(milliseconds: 150),
              placeholder: (_, __) => const ColoredBox(color: Color(0x33FFFFFF)),
              errorWidget: (_, __, ___) => const Center(child: Icon(Icons.broken_image_rounded, color: Colors.white70)),
            );
    }
    return GestureDetector(
      onTap: () => _open(context),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
          width: w,
          child: AspectRatio(
            aspectRatio: ar,
            child: Stack(fit: StackFit.expand, children: [
              img,
              if (isVideo && m.progress == null)
                Center(
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: const BoxDecoration(color: Colors.black45, shape: BoxShape.circle),
                    child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 34),
                  ),
                ),
              if (m.progress != null)
                Container(
                  color: Colors.black38,
                  child: Center(
                    child: SizedBox(
                      width: 46,
                      height: 46,
                      child: CircularProgressIndicator(
                        value: m.progress,
                        strokeWidth: 4,
                        color: Colors.white,
                        backgroundColor: Colors.white24,
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, double maxW) {
    if (_isMedia) return _mediaContent(context, maxW);
    if (m.type == MsgType.file) {
      return GestureDetector(
        onTap: () => _open(context),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          m.progress != null
              ? SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(value: m.progress, strokeWidth: 3, color: mine ? Colors.white : C.violet))
              : Icon(Icons.insert_drive_file_rounded, color: mine ? Colors.white : C.violet, size: 28),
          const SizedBox(width: 10),
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.text, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(15.5, FontWeight.w800, mine ? Colors.white : C.ink)),
              Text(fmtSize(m.size), style: ts(12.5, FontWeight.w600, mine ? Colors.white70 : C.inkSoft)),
            ]),
          ),
        ]),
      );
    }
    final st = ts(18, FontWeight.w700, mine ? Colors.white : C.ink, h: 1.25);
    if (_jumbo) return MochiText(m.text.trim(), style: st, emojiSize: 66);
    return MochiText(m.text, style: st);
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
        return const Icon(Icons.done_all_rounded, size: 18, color: C.violet);
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxW = MediaQuery.sizeOf(context).width * 0.68;
    final viaSms = m.via == 'sms';
    final pad = _jumbo
        ? const EdgeInsets.all(2)
        : (_isMedia ? const EdgeInsets.all(5) : const EdgeInsets.symmetric(horizontal: 20, vertical: 13));
    final time = '${viaSms ? 'SMS \u00b7 ' : ''}${fmtTime(m.ts)}';

    if (mine) {
      return MochiPop(
        animate: animate,
        origin: Alignment.bottomRight,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(60, 5, 14, 5),
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Row(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.end, children: [
              Padding(padding: const EdgeInsets.only(right: 6, bottom: 6), child: _ticks()),
              Container(
                constraints: BoxConstraints(maxWidth: maxW),
                padding: pad,
                decoration: _jumbo
                    ? null
                    : BoxDecoration(
                        gradient: C.sentGradient,
                        borderRadius: BorderRadius.circular(26),
                        border: Border.all(color: Colors.white.withOpacity(0.45)),
                        boxShadow: const [BoxShadow(color: Color(0x447B4DFF), blurRadius: 12, offset: Offset(0, 5))],
                      ),
                child: _content(context, maxW),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 4, right: 4),
              child: Text(time, style: ts(12.5, FontWeight.w600, C.inkSoft)),
            ),
          ]),
        ),
      );
    }
    return MochiPop(
      animate: animate,
      origin: Alignment.bottomLeft,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 5, 60, 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          MochiAvatar(kind: avatar, size: 40),
          const SizedBox(width: 10),
          Flexible(
            child: Container(
              constraints: BoxConstraints(maxWidth: maxW),
              padding: _jumbo
                  ? const EdgeInsets.fromLTRB(2, 2, 2, 4)
                  : (_isMedia ? const EdgeInsets.fromLTRB(5, 5, 5, 8) : const EdgeInsets.fromLTRB(20, 12, 20, 10)),
              decoration: _jumbo
                  ? null
                  : BoxDecoration(
                      color: const Color(0xCCFFFFFF),
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(color: C.glassBorder, width: 1.2),
                      boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 10, offset: Offset(0, 4))],
                    ),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                _content(context, maxW),
                const SizedBox(height: 4),
                Padding(
                  padding: EdgeInsets.only(left: _isMedia ? 8 : 0),
                  child: Text(time, style: ts(12.5, FontWeight.w600, C.inkSoft)),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class ImageViewerScreen extends StatelessWidget {
  final String url;
  const ImageViewerScreen({super.key, required this.url});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        Positioned.fill(
          child: InteractiveViewer(
            maxScale: 5,
            child: Center(
              child: CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.contain,
                placeholder: (_, __) => const Center(child: CircularProgressIndicator(color: Colors.white)),
                errorWidget: (_, __, ___) => const Icon(Icons.broken_image_rounded, color: Colors.white54, size: 48),
              ),
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: GlassIconButton(icon: Icons.close_rounded, onTap: () => Navigator.of(context).pop()),
          ),
        ),
      ]),
    );
  }
}

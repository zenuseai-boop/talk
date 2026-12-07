import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/message.dart';
import '../services/chat_repository.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import '../widgets/bubble.dart';
import '../widgets/glass_nav.dart';
import '../widgets/mochi_motion.dart';
import 'home_shell.dart';

/// Mock-up image 4. Opened from the chat ⋮ menu.
class MediaScreen extends StatefulWidget {
  final String chatId;
  final String initialFilter; // All | Photos | Videos | Files
  const MediaScreen({super.key, required this.chatId, this.initialFilter = 'All'});
  @override
  State<MediaScreen> createState() => _MediaScreenState();
}

class _MediaScreenState extends State<MediaScreen> {
  late String _f = widget.initialFilter;
  int _cols = 3;
  late final Stream<List<ChatMessage>> _s = ChatRepository.instance.watchMedia(widget.chatId);

  bool _match(ChatMessage m) {
    switch (_f) {
      case 'Photos':
        return m.type == MsgType.image;
      case 'Videos':
        return m.type == MsgType.video;
      case 'Files':
        return m.type == MsgType.file;
      default:
        return true;
    }
  }

  int get _navIndex => _f == 'Files' ? 3 : 2;

  void _nav(int i) {
    if (i == 2) return setState(() => _f = 'All');
    if (i == 3) return setState(() => _f = 'Files');
    HomeShell.tab.value = i == 0 ? 0 : (i == 1 ? 1 : 3);
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    return MochiBg(
      asset: Bg.bokeh,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBody: true,
        bottomNavigationBar: GlassNav(items: mediaNav, index: _navIndex, onTap: _nav),
        body: SafeArea(
          bottom: false,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 6),
              child: Row(children: [
                IconButton(icon: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 30), onPressed: () => Navigator.of(context).pop()),
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: const LinearGradient(colors: [Color(0xFF6C8CFF), Color(0xFF8E5CF7)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                    border: Border.all(color: Colors.white.withOpacity(0.7)),
                  ),
                  child: const Icon(Icons.photo_rounded, color: Colors.white, size: 30),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text('Shared Media', style: ts(24, FontWeight.w900, Colors.white))),
                GlassIconButton(icon: Icons.search_rounded, onTap: () {}),
                const SizedBox(width: 8),
                GlassIconButton(icon: Icons.grid_view_rounded, onTap: () => setState(() => _cols = _cols == 3 ? 2 : 3)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
              child: Glass(
                radius: 34,
                blur: 0,
                fill: const Color(0x40FFFFFF),
                padding: const EdgeInsets.all(8),
                child: Row(children: [
                  for (final f in const [
                    ['All', Icons.photo_library_rounded],
                    ['Photos', Icons.image_outlined],
                    ['Videos', Icons.play_circle_outline_rounded],
                    ['Files', Icons.description_outlined],
                  ])
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _f = f[0] as String),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(28),
                            color: _f == f[0] ? Colors.white.withOpacity(0.8) : Colors.white.withOpacity(0.18),
                            border: Border.all(color: Colors.white.withOpacity(0.6)),
                          ),
                          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Icon(f[1] as IconData, size: 20, color: C.violetDeep),
                            const SizedBox(width: 4),
                            Flexible(child: Text(f[0] as String, overflow: TextOverflow.ellipsis, style: ts(14, FontWeight.w800, C.violetDeep))),
                          ]),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
            Expanded(
              child: StreamBuilder<List<ChatMessage>>(
                stream: _s,
                builder: (_, snap) {
                  final items = (snap.data ?? const <ChatMessage>[]).where(_match).toList();
                  if (items.isEmpty) {
                    return Center(child: Text('Nothing shared yet', style: ts(16, FontWeight.w700, C.inkSoft)));
                  }
                  return GridView.builder(
                    cacheExtent: 600,
                    padding: const EdgeInsets.fromLTRB(6, 0, 6, 130),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: _cols, mainAxisSpacing: 4, crossAxisSpacing: 4, childAspectRatio: 0.9),
                    itemCount: items.length,
                    itemBuilder: (_, i) => _tile(items[i]),
                  );
                },
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _tile(ChatMessage m) {
    final isImg = m.type == MsgType.image;
    return GestureDetector(
      onTap: () {
        if (m.mediaUrl == null) return;
        if (isImg) {
          Navigator.of(context).push(MochiPageRoute(builder: (_) => ImageViewerScreen(url: m.mediaUrl!)));
        } else {
          launchUrl(Uri.parse(m.mediaUrl!), mode: LaunchMode.externalApplication);
        }
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(fit: StackFit.expand, children: [
          if ((m.thumbUrl ?? (isImg ? m.mediaUrl : null)) != null)
            CachedNetworkImage(
              imageUrl: (m.thumbUrl ?? m.mediaUrl)!,
              fit: BoxFit.cover,
              memCacheWidth: 400,
              errorWidget: (_, __, ___) => Container(color: Colors.white24),
            )
          else
            Container(
              decoration: const BoxDecoration(
                  gradient: LinearGradient(colors: [Color(0xFFB9A4FF), Color(0xFFFFC2F0)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
              child: Icon(m.type == MsgType.video ? Icons.movie_rounded : Icons.insert_drive_file_rounded, color: Colors.white, size: 44),
            ),
          Positioned(
            top: 8,
            right: 8,
            child: Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(12)),
              child: Icon(isImg ? Icons.image_rounded : (m.type == MsgType.video ? Icons.play_arrow_rounded : Icons.description_rounded),
                  color: Colors.white, size: 20),
            ),
          ),
          Positioned(
            left: 8,
            bottom: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(14)),
              child: Text(fmtSize(m.size), style: ts(13, FontWeight.w800, Colors.white)),
            ),
          ),
        ]),
      ),
    );
  }
}

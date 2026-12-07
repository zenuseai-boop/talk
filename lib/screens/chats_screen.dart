import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/chat_repository.dart';
import '../services/friends_service.dart';
import '../services/presence_service.dart';
import '../services/profile_store.dart';
import '../theme.dart';
import '../widgets/mochi_emoji.dart';
import '../widgets/glass.dart';
import '../widgets/mochi_avatar.dart';
import '../widgets/mochi_motion.dart';
import '../widgets/mode_banner.dart';
import 'add_friend_screen.dart';
import 'chat_screen.dart';

/// Chats tab: every friend you have talked to, newest first.
class ChatsScreen extends StatefulWidget {
  const ChatsScreen({super.key});
  @override
  State<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends State<ChatsScreen> {
  String _filter = 'All';
  String _q = '';

  static String when(int ts) {
    final d = DateTime.fromMillisecondsSinceEpoch(ts), n = DateTime.now();
    final days = DateTime(n.year, n.month, n.day).difference(DateTime(d.year, d.month, d.day)).inDays;
    if (days == 0) return DateFormat('h:mm a').format(d);
    if (days == 1) return 'Yesterday';
    if (days < 7) return DateFormat('EEE').format(d);
    return DateFormat('d MMM').format(d);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 18, 0),
          child: Row(children: [
            Expanded(child: Text('Chats', style: ts(32, FontWeight.w900, Colors.white))),
            GlassIconButton(
                icon: Icons.person_add_alt_1_rounded,
                onTap: () => Navigator.of(context).push(MochiPageRoute(builder: (_) => const AddFriendScreen()))),
            const SizedBox(width: 10),
            GlassIconButton(icon: Icons.more_horiz_rounded, onTap: () => HomeShell1.goSettings()),
          ]),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.only(left: 20),
          child: Stack(clipBehavior: Clip.none, children: [
            Row(children: [
              Expanded(
                child: Glass(
                  radius: 30,
                  blur: 0,
                  fill: const Color(0x66FFFFFF),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(children: [
                    const Icon(Icons.search_rounded, color: C.inkSoft, size: 24),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        onChanged: (v) => setState(() => _q = v.toLowerCase()),
                        style: ts(16, FontWeight.w700, C.ink),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          hintText: 'Search chats or contacts...',
                          hintStyle: ts(16, FontWeight.w600, C.inkSoft),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
              const SizedBox(width: 120),
            ]),
            Positioned(
              right: -4,
              top: -52,
              child: IgnorePointer(child: MochiBreath(child: Image.asset('assets/mochi/sprite_blue.png', width: 150))),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
            for (final f in ['All', 'Unread'])
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: GlassPill(
                  label: f,
                  selected: _filter == f,
                  onTap: () => setState(() => _filter = f),
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 9),
                ),
              ),
          ]),
        ),
        const ModeBanner(),
        Expanded(
          child: ValueListenableBuilder<List<Person>>(
            valueListenable: FriendsService.friends,
            builder: (_, friends, __) => ValueListenableBuilder<Map<String, ChatSummary>>(
              valueListenable: ChatRepository.instance.summaries,
              builder: (_, sums, __) {
                final rows = <_Row>[];
                for (final f in friends) {
                  final s = sums[f.uid];
                  if (s == null) continue;
                  if (_filter == 'Unread' && s.unread == 0) continue;
                  if (_q.isNotEmpty &&
                      !(f.name.toLowerCase().contains(_q) ||
                          f.username.contains(_q) ||
                          s.preview.toLowerCase().contains(_q))) {
                    continue;
                  }
                  rows.add(_Row(f, s));
                }
                rows.sort((a, b) => b.s.lastTs.compareTo(a.s.lastTs));
                if (rows.isEmpty) return _empty(friends.isEmpty);
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 120),
                  itemCount: rows.length,
                  itemBuilder: (_, i) => _ChatTile(key: ValueKey(rows[i].f.uid), row: rows[i]),
                );
              },
            ),
          ),
        ),
      ]),
    );
  }

  Widget _empty(bool noFriends) => Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 36),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(noFriends ? 'No friends yet' : (_filter == 'Unread' ? 'All caught up' : 'No chats yet'),
                style: ts(20, FontWeight.w900, C.ink)),
            const SizedBox(height: 6),
            Text(
              noFriends
                  ? 'Add someone by username or QR and say hi.'
                  : 'Open Contacts and start a chat.',
              textAlign: TextAlign.center,
              style: ts(15, FontWeight.w600, C.inkSoft),
            ),
            if (noFriends) ...[
              const SizedBox(height: 16),
              Squish(
                onTap: () => Navigator.of(context).push(MochiPageRoute(builder: (_) => const AddFriendScreen())),
                child: Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(30)),
                  child: Text('Add friend', style: ts(17, FontWeight.w800, Colors.white)),
                ),
              ),
            ],
          ]),
        ),
      );
}

class _Row {
  final Person f;
  final ChatSummary s;
  _Row(this.f, this.s);
}

class _ChatTile extends StatefulWidget {
  final _Row row;
  const _ChatTile({super.key, required this.row});
  @override
  State<_ChatTile> createState() => _ChatTileState();
}

class _ChatTileState extends State<_ChatTile> {
  late final Stream<UserStatus> _status = PresenceService.instance.watchUser(widget.row.f.uid);

  @override
  Widget build(BuildContext context) {
    final f = widget.row.f, s = widget.row.s;
    final mine = s.lastFrom == ProfileStore.profile.uid;
    return Squish(
      depth: 0.03,
      onTap: () => Navigator.of(context).push(MochiPageRoute(builder: (_) => ChatScreen(friend: f))),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          StreamBuilder<UserStatus>(
            stream: _status,
            builder: (_, st) => MochiAvatar(kind: f.avatar, size: 62, online: st.data?.online ?? false),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(19, FontWeight.w800, C.ink)),
              const SizedBox(height: 3),
              MochiText('${mine ? 'You: ' : ''}${s.preview}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  emojiSize: 22,
                  style: ts(16, s.unread > 0 ? FontWeight.w800 : FontWeight.w600, s.unread > 0 ? C.ink : C.inkSoft)),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(_ChatsScreenState.when(s.lastTs), style: ts(13.5, FontWeight.w600, C.inkSoft)),
            const SizedBox(height: 6),
            if (s.unread > 0)
              TweenAnimationBuilder<double>(
                key: ValueKey(s.unread),
                tween: Tween(begin: 0.4, end: 1),
                duration: const Duration(milliseconds: 600),
                curve: Curves.elasticOut,
                builder: (_, v, child) => Transform.scale(scale: v, child: child),
                child: Container(
                  constraints: const BoxConstraints(minWidth: 26),
                  height: 26,
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(13),
                      gradient: const LinearGradient(colors: [Color(0xFF9B6BFF), Color(0xFF6C63F2)])),
                  child: Text(s.unread > 99 ? '99+' : '${s.unread}', style: ts(13, FontWeight.w800, Colors.white)),
                ),
              )
            else
              const SizedBox(height: 26),
          ]),
        ]),
      ),
    );
  }
}

/// Tiny navigation helpers so ChatsScreen does not import HomeShell (cycle).
class HomeShell1 {
  static void Function(int)? setTab;
  static void goContacts() => setTab?.call(1);
  static void goSettings() => setTab?.call(3);
}

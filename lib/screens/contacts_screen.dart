import 'package:flutter/material.dart';
import '../services/friends_service.dart';
import '../services/presence_service.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import '../widgets/mochi_avatar.dart';
import '../widgets/mochi_motion.dart';
import 'add_friend_screen.dart';
import 'chat_screen.dart';
import 'my_qr_screen.dart';

/// Friends list. Add by username or QR, tap to chat, long-press to remove.
class ContactsScreen extends StatefulWidget {
  const ContactsScreen({super.key});
  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  String _q = '';

  void _go(Widget w) => Navigator.of(context).push(MochiPageRoute(builder: (_) => w));

  Future<void> _remove(Person p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Remove ${p.name}?'),
        content: const Text('They will disappear from your contacts. Your chat history stays on the server.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok == true) {
      try {
        await FriendsService.remove(p);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 18, 0),
          child: Row(children: [
            Expanded(child: Text('Contacts', style: ts(32, FontWeight.w900, Colors.white))),
            GlassIconButton(icon: Icons.qr_code_2_rounded, onTap: () => _go(const MyQrScreen())),
            const SizedBox(width: 10),
            GlassIconButton(icon: Icons.person_add_alt_1_rounded, onTap: () => _go(const AddFriendScreen())),
          ]),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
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
                    hintText: 'Search friends...',
                    hintStyle: ts(16, FontWeight.w600, C.inkSoft),
                  ),
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ValueListenableBuilder<List<Person>>(
            valueListenable: FriendsService.friends,
            builder: (_, all, __) {
              final l = all.where((f) => _q.isEmpty || f.name.toLowerCase().contains(_q) || f.username.contains(_q)).toList();
              if (all.isEmpty) return _empty();
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 130),
                itemCount: l.length,
                itemBuilder: (_, i) => _FriendTile(
                  key: ValueKey(l[i].uid),
                  p: l[i],
                  onOpen: () => _go(ChatScreen(friend: l[i])),
                  onRemove: () => _remove(l[i]),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }

  Widget _empty() => Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 36),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            MochiBreath(child: Image.asset('assets/mochi/sprite_peach.png', width: 120)),
            const SizedBox(height: 10),
            Text('Add your first friend', style: ts(22, FontWeight.w900, C.ink)),
            const SizedBox(height: 6),
            Text('Search a username or scan a QR code. No phone number needed.',
                textAlign: TextAlign.center, style: ts(15, FontWeight.w600, C.inkSoft)),
            const SizedBox(height: 18),
            Squish(
              onTap: () => _go(const AddFriendScreen()),
              child: Container(
                height: 54,
                padding: const EdgeInsets.symmetric(horizontal: 30),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(30)),
                child: Text('Add friend', style: ts(18, FontWeight.w800, Colors.white)),
              ),
            ),
          ]),
        ),
      );
}

class _FriendTile extends StatefulWidget {
  final Person p;
  final VoidCallback onOpen, onRemove;
  const _FriendTile({super.key, required this.p, required this.onOpen, required this.onRemove});
  @override
  State<_FriendTile> createState() => _FriendTileState();
}

class _FriendTileState extends State<_FriendTile> {
  late final Stream<UserStatus> _status = PresenceService.instance.watchUser(widget.p.uid);

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    return Squish(
      depth: 0.03,
      onTap: widget.onOpen,
      onLongPress: widget.onRemove,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: StreamBuilder<UserStatus>(
          stream: _status,
          builder: (_, st) {
            final online = st.data?.online ?? false;
            return Row(children: [
              MochiAvatar(kind: p.avatar, size: 58, online: online),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(18.5, FontWeight.w800, C.ink)),
                  Text('@${p.username}', style: ts(14.5, FontWeight.w700, C.violet)),
                ]),
              ),
              Text(online ? 'Online' : '', style: ts(14, FontWeight.w800, C.online)),
            ]);
          },
        ),
      ),
    );
  }
}

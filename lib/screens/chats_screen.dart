import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/message.dart';
import '../services/chat_repository.dart';
import '../services/presence_service.dart';
import '../services/profile_store.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import '../widgets/mochi_avatar.dart';
import '../widgets/mode_banner.dart';
import 'chat_screen.dart';

/// Mock-up image 2 (title says "Contacts", Chats tab selected).
class ChatsScreen extends StatefulWidget {
  const ChatsScreen({super.key});
  @override
  State<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends State<ChatsScreen> {
  String _filter = 'All';
  String _q = '';
  late final Stream<List<ChatMessage>> _msgs = ChatRepository.instance.watch();
  late final Stream<PartnerStatus> _status = PresenceService.instance.watchPartner();

  String _when(int ts) {
    final d = DateTime.fromMillisecondsSinceEpoch(ts), n = DateTime.now();
    final days = DateTime(n.year, n.month, n.day).difference(DateTime(d.year, d.month, d.day)).inDays;
    if (days == 0) return DateFormat('h:mm a').format(d);
    if (days == 1) return 'Yesterday';
    if (days < 7) return DateFormat('EEE').format(d);
    return DateFormat('d MMM').format(d);
  }

  String _preview(ChatMessage m) {
    switch (m.type) {
      case MsgType.image:
        return '\u{1F4F7} Photo';
      case MsgType.video:
        return '\u{1F3AC} Video';
      case MsgType.file:
        return '\u{1F4C4} ${m.text}';
      case MsgType.text:
        return m.text;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ProfileStore.profile;
    return SafeArea(
      bottom: false,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 18, 0),
          child: Row(children: [
            Expanded(child: Text('Contacts', style: ts(32, FontWeight.w900, Colors.white))),
            GlassIconButton(icon: Icons.add_rounded, onTap: () => HomeShell1.goContacts()),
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
                  fill: const Color(0x4DFFFFFF),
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
            Positioned(right: -4, top: -52, child: IgnorePointer(child: Image.asset('assets/mochi/sprite_blue.png', width: 150))),
          ]),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
            for (final f in ['All', 'Online', 'Groups', 'Calls'])
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: GlassPill(
                  label: f,
                  selected: _filter == f,
                  onTap: () => setState(() => _filter = f),
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 9),
                  leading: f == 'Online'
                      ? Container(width: 14, height: 14, decoration: const BoxDecoration(color: C.online, shape: BoxShape.circle))
                      : null,
                ),
              ),
          ]),
        ),
        const ModeBanner(),
        Expanded(
          child: StreamBuilder<PartnerStatus>(
            stream: _status,
            builder: (_, st) {
              final online = st.data?.online ?? false;
              return StreamBuilder<List<ChatMessage>>(
                stream: _msgs,
                builder: (_, snap) {
                  final list = snap.data ?? const <ChatMessage>[];
                  final last = list.isEmpty ? null : list.last;
                  final lr = ProfileStore.lastRead(ChatRepository.instance.chatId);
                  final unread = list.where((m) => m.fromPhone == p.partnerPhone && m.ts > lr).length;
                  final matches = (p.partnerName.toLowerCase().contains(_q) ||
                      (last != null && _preview(last).toLowerCase().contains(_q)));
                  final show = (_filter == 'All' || (_filter == 'Online' && online)) && matches;
                  if (!show) {
                    return Center(
                      child: Text(_filter == 'Groups' || _filter == 'Calls' ? 'Coming soon' : 'No chats',
                          style: ts(16, FontWeight.w700, C.inkSoft)),
                    );
                  }
                  return ListView(padding: const EdgeInsets.fromLTRB(20, 6, 20, 120), children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: () async {
                        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChatScreen()));
                        if (mounted) setState(() {});
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(children: [
                          MochiAvatar(kind: p.partnerAvatar, size: 62, online: online),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(p.partnerName, style: ts(19, FontWeight.w800, C.ink)),
                              const SizedBox(height: 3),
                              Text(last == null ? 'Say hi \u{1F44B}' : _preview(last),
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(16, FontWeight.w600, C.inkSoft)),
                            ]),
                          ),
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Text(last == null ? '' : _when(last.ts), style: ts(13.5, FontWeight.w600, C.inkSoft)),
                            const SizedBox(height: 6),
                            if (unread > 0)
                              Container(
                                width: 26,
                                height: 26,
                                alignment: Alignment.center,
                                decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: LinearGradient(colors: [Color(0xFF9B6BFF), Color(0xFF6C63F2)])),
                                child: Text('$unread', style: ts(13, FontWeight.w800, Colors.white)),
                              )
                            else
                              const SizedBox(height: 26),
                          ]),
                        ]),
                      ),
                    ),
                  ]);
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}

/// Tiny navigation helpers so ChatsScreen does not import HomeShell (cycle).
class HomeShell1 {
  static void Function(int)? setTab;
  static void goContacts() => setTab?.call(1);
  static void goSettings() => setTab?.call(3);
}

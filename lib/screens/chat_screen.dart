import 'package:flutter/material.dart';
import '../models/message.dart';
import '../services/chat_repository.dart';
import '../services/connectivity_service.dart';
import '../services/friends_service.dart';
import '../services/presence_service.dart';
import '../services/profile_store.dart';
import '../theme.dart';
import '../widgets/bubble.dart';
import '../widgets/day_chip.dart';
import '../widgets/glass.dart';
import '../widgets/mochi_avatar.dart';
import '../widgets/mochi_emoji.dart';
import '../widgets/mochi_emoji_panel.dart';
import '../widgets/mochi_motion.dart';
import '../widgets/mode_banner.dart';
import 'media_picker_screen.dart';
import 'media_screen.dart';

/// Chat with one friend (mock-up images 3 + 5).
class ChatScreen extends StatefulWidget {
  final Person friend;
  const ChatScreen({super.key, required this.friend});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _ctrl = MochiTextController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  bool _emojiOpen = false;
  final _repo = ChatRepository.instance;

  late final String _chatId = widget.friend.chatId;
  int _limit = 100;
  late Stream<List<ChatMessage>> _msgs = _repo.watch(_chatId, limit: _limit);
  late final Stream<UserStatus> _status = PresenceService.instance.watchUser(widget.friend.uid);

  // which bubbles are brand new (they pop in); the first load is not animated
  final _known = <String>{};
  final _fresh = <String>{};
  bool _first = true;
  bool _loadingMore = false;
  int _lastLen = 0;
  int _lastMarked = 0;

  Person get f => widget.friend;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      // typing with the phone keyboard closes the emoji panel
      if (_focus.hasFocus && _emojiOpen) _emojiOpen = false;
      setState(() {});
    });
    _scroll.addListener(_onScroll);
    _repo.markRead(_chatId);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients || _loadingMore || _lastLen < _limit) return;
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300) {
      _loadingMore = true;
      setState(() {
        _limit += 100;
        _first = true;
        _msgs = _repo.watch(_chatId, limit: _limit);
      });
      Future.delayed(const Duration(seconds: 1), () => _loadingMore = false);
    }
  }

  // ---------------------------------------------------------- text editing
  void _insert(String s) {
    final v = _ctrl.value;
    final sel = v.selection;
    final start = sel.isValid ? sel.start : v.text.length;
    final end = sel.isValid ? sel.end : v.text.length;
    final t = v.text.replaceRange(start, end, s);
    _ctrl.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: start + s.length));
  }

  void _backspace() {
    final v = _ctrl.value;
    final sel = v.selection;
    final start = sel.isValid ? sel.start : v.text.length;
    final end = sel.isValid ? sel.end : v.text.length;
    if (start != end) {
      _ctrl.value = TextEditingValue(
          text: v.text.replaceRange(start, end, ''), selection: TextSelection.collapsed(offset: start));
    } else if (start > 0) {
      final runes = v.text.substring(0, start).runes.toList()..removeLast();
      final before = String.fromCharCodes(runes);
      _ctrl.value = TextEditingValue(
          text: before + v.text.substring(start), selection: TextSelection.collapsed(offset: before.length));
    }
  }

  void _toggleEmoji() {
    if (_emojiOpen) {
      setState(() => _emojiOpen = false);
      _focus.requestFocus();
    } else {
      _focus.unfocus();
      setState(() => _emojiOpen = true);
    }
  }

  Future<void> _send() async {
    final t = _ctrl.text;
    if (t.trim().isEmpty) return;
    _ctrl.clear();
    final r = await _repo.sendText(f, t);
    if (!r.ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r.error ?? 'Failed')));
    }
  }

  /// Opens OUR media picker (not the phone's default one).
  Future<void> _attach() async {
    _focus.unfocus();
    if (_emojiOpen) setState(() => _emojiOpen = false);
    final items = await Navigator.of(context)
        .push<List<OutgoingMedia>>(MochiPageRoute(builder: (_) => const MediaPickerScreen()));
    if (items == null || items.isEmpty) return;
    final r = await _repo.sendMedia(f, items);
    if (!r.ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r.error ?? 'Failed')));
    }
  }

  void _soon(String what) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text('$what is not available in this version.')));

  // ------------------------------------------------------------------ build
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final panelH = (size.height * 0.44).clamp(300.0, 400.0).toDouble();
    return PopScope(
      canPop: !_emojiOpen,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _emojiOpen) setState(() => _emojiOpen = false);
      },
      child: MochiBg(
        asset: Bg.cloud,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          resizeToAvoidBottomInset: true,
          body: SafeArea(
            bottom: false,
            child: Column(children: [
              _header(),
              const ModeBanner(),
              Expanded(child: _list()),
              _inputBar(),
              if (_emojiOpen)
                MochiEmojiPanel(
                  height: panelH,
                  onPick: (e) => _insert(MochiEmojis.char(e)),
                  onBackspace: _backspace,
                )
              else
                SizedBox(height: MediaQuery.of(context).padding.bottom),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
      child: StreamBuilder<UserStatus>(
        stream: _status,
        builder: (_, st) {
          final online = st.data?.online ?? false;
          final name = (st.data?.name?.isNotEmpty ?? false) ? st.data!.name! : f.name;
          final avatar = st.data?.avatar ?? f.avatar;
          return Row(children: [
            IconButton(
              icon: const Icon(Icons.chevron_left_rounded, color: Colors.white, size: 36),
              onPressed: () => Navigator.of(context).pop(),
            ),
            MochiAvatar(kind: avatar, size: 52, online: online),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(19, FontWeight.w800, Colors.white)),
                ListenableBuilder(
                  listenable: ConnectivityService.instance,
                  builder: (_, __) => Text(
                    ConnectivityService.instance.smsMode ? 'SMS mode' : (online ? 'Online' : '@${f.username}'),
                    style: ts(14, FontWeight.w700, Colors.white.withOpacity(0.78)),
                  ),
                ),
              ]),
            ),
            IconButton(icon: const Icon(Icons.phone_outlined, color: Colors.white, size: 28), onPressed: () => _soon('Calling')),
            IconButton(icon: const Icon(Icons.videocam_outlined, color: Colors.white, size: 30), onPressed: () => _soon('Video calling')),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert_rounded, color: Colors.white, size: 28),
              onSelected: (v) => Navigator.of(context).push(MochiPageRoute(
                  builder: (_) => MediaScreen(chatId: _chatId, initialFilter: v == 'files' ? 'Files' : 'All'))),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'media', child: Text('Shared media')),
                PopupMenuItem(value: 'files', child: Text('Files')),
              ],
            ),
          ]);
        },
      ),
    );
  }

  bool _sameDay(int a, int b) {
    final x = DateTime.fromMillisecondsSinceEpoch(a), y = DateTime.fromMillisecondsSinceEpoch(b);
    return x.year == y.year && x.month == y.month && x.day == y.day;
  }

  Widget _list() {
    return StreamBuilder<List<ChatMessage>>(
      stream: _msgs,
      builder: (_, snap) {
        final list = snap.data ?? const <ChatMessage>[];
        _lastLen = list.length;

        // decide which bubbles pop in (only messages that appear AFTER the first load)
        if (snap.hasData) {
          if (_first) {
            _known
              ..clear()
              ..addAll(list.map((m) => m.id));
            _first = false;
          } else {
            for (final m in list) {
              if (_known.add(m.id)) {
                _fresh.add(m.id);
                Future.delayed(const Duration(milliseconds: 900), () => _fresh.remove(m.id));
              }
            }
          }
          if (list.isNotEmpty) {
            final last = list.last;
            if (last.from == f.uid && last.ts > _lastMarked) {
              _lastMarked = last.ts;
              _repo.markRead(_chatId);
            }
          }
        }

        // newest message is index 0 (reverse list): stays glued to the bottom, no scroll jumping
        return ListView.builder(
          controller: _scroll,
          reverse: true,
          padding: const EdgeInsets.only(top: 8, bottom: 12),
          itemCount: list.length,
          itemBuilder: (_, i) {
            final idx = list.length - 1 - i;
            final m = list[idx];
            final showDay = idx == 0 || !_sameDay(list[idx - 1].ts, m.ts);
            final mine = m.from == ProfileStore.profile.uid;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (showDay) DayChip(day: DateTime.fromMillisecondsSinceEpoch(m.ts)),
              ChatBubble(
                key: ValueKey(m.id),
                m: m,
                mine: mine,
                avatar: f.avatar,
                animate: _fresh.contains(m.id),
              ),
            ]);
          },
        );
      },
    );
  }

  Widget _inputBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
      child: Glass(
        radius: 36,
        fill: const Color(0x66FFFFFF),
        padding: const EdgeInsets.all(8),
        child: Row(children: [
          GradientCircle(icon: Icons.add_rounded, size: 46, onTap: _attach),
          const SizedBox(width: 8),
          Expanded(
            child: Glass(
              radius: 30,
              blur: 0,
              fill: const Color(0x66FFFFFF),
              padding: const EdgeInsets.only(left: 18, right: 10),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    focusNode: _focus,
                    minLines: 1,
                    maxLines: 4,
                    showCursor: true,
                    cursorColor: C.violet,
                    keyboardType: TextInputType.multiline,
                    style: ts(17, FontWeight.w700, C.ink),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: 'Type a message...',
                      hintStyle: ts(17, FontWeight.w600, C.inkSoft),
                    ),
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _toggleEmoji,
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: _emojiOpen
                        ? const Icon(Icons.keyboard_alt_outlined, color: C.violet, size: 32)
                        : SizedBox(width: 34, height: 34, child: MochiEmojiView(MochiEmojis.byId('happy'))),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(width: 8),
          GradientCircle(icon: Icons.send_rounded, size: 50, onTap: _send),
        ]),
      ),
    );
  }
}

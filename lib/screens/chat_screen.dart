import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/message.dart';
import '../services/chat_repository.dart';
import '../services/connectivity_service.dart';
import '../services/presence_service.dart';
import '../services/profile_store.dart';
import '../theme.dart';
import '../widgets/bubble.dart';
import '../widgets/day_chip.dart';
import '../widgets/glass.dart';
import '../widgets/mochi_avatar.dart';
import '../widgets/mochi_keyboard.dart';
import '../widgets/mode_banner.dart';
import 'media_screen.dart';

/// Mock-up images 3 + 5.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  late bool _systemKb = !ProfileStore.profile.mochiKeyboard;
  late final Stream<List<ChatMessage>> _msgs = ChatRepository.instance.watch();
  late final Stream<PartnerStatus> _status = PresenceService.instance.watchPartner();
  int _lastCount = 0;

  Profile get p => ProfileStore.profile;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------- text editing
  void _insert(String s) {
    final v = _ctrl.value;
    final sel = v.selection;
    final start = sel.isValid ? sel.start : v.text.length;
    final end = sel.isValid ? sel.end : v.text.length;
    final t = v.text.replaceRange(start, end, s);
    _ctrl.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: start + s.length));
    setState(() {});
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
    setState(() {});
  }

  void _toggleKeyboard() {
    setState(() => _systemKb = !_systemKb);
    _focus.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  Future<void> _send() async {
    final t = _ctrl.text;
    if (t.trim().isEmpty) return;
    _ctrl.clear();
    setState(() {});
    final r = await ChatRepository.instance.sendText(t);
    if (!r.ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r.error ?? 'Failed')));
    }
  }

  Future<void> _attach() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (x == null) return;
    final r = await ChatRepository.instance.sendMedia(File(x.path), MsgType.image);
    if (!r.ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r.error ?? 'Failed')));
    }
  }

  void _soon(String what) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text('$what is not available in this version.')));

  // ------------------------------------------------------------------ build
  @override
  Widget build(BuildContext context) {
    final showMochiKb = !_systemKb && _focus.hasFocus;
    return MochiBg(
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
            if (showMochiKb)
              MochiKeyboard(
                onText: _insert,
                onBackspace: _backspace,
                onEnter: _send,
                onSwitchToSystem: _toggleKeyboard,
              )
            else
              SizedBox(height: MediaQuery.of(context).padding.bottom),
          ]),
        ),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
      child: StreamBuilder<PartnerStatus>(
        stream: _status,
        builder: (_, st) {
          final online = st.data?.online ?? false;
          return Row(children: [
            IconButton(
              icon: const Icon(Icons.chevron_left_rounded, color: Colors.white, size: 36),
              onPressed: () => Navigator.of(context).pop(),
            ),
            MochiAvatar(kind: p.partnerAvatar, size: 52, online: online),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.partnerName, style: ts(19, FontWeight.w800, Colors.white)),
                ListenableBuilder(
                  listenable: ConnectivityService.instance,
                  builder: (_, __) => Text(
                    ConnectivityService.instance.smsMode ? 'SMS mode' : (online ? 'Online' : 'Offline'),
                    style: ts(14, FontWeight.w700, Colors.white.withOpacity(0.78)),
                  ),
                ),
              ]),
            ),
            IconButton(icon: const Icon(Icons.phone_outlined, color: Colors.white, size: 28), onPressed: () => _soon('Calling')),
            IconButton(icon: const Icon(Icons.videocam_outlined, color: Colors.white, size: 30), onPressed: () => _soon('Video calling')),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert_rounded, color: Colors.white, size: 28),
              onSelected: (v) => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => MediaScreen(initialFilter: v == 'files' ? 'Files' : 'All'))),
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

  Widget _list() {
    return StreamBuilder<List<ChatMessage>>(
      stream: _msgs,
      builder: (_, snap) {
        final list = snap.data ?? const <ChatMessage>[];
        if (list.length != _lastCount) {
          _lastCount = list.length;
          if (list.isNotEmpty) ProfileStore.setLastRead(ChatRepository.instance.chatId, list.last.ts);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent,
                duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
          });
        }
        final items = <Widget>[];
        DateTime? prev;
        for (final m in list) {
          final d = DateTime.fromMillisecondsSinceEpoch(m.ts);
          if (prev == null || prev.year != d.year || prev.month != d.month || prev.day != d.day) {
            items.add(DayChip(day: d));
            prev = d;
          }
          items.add(ChatBubble(m: m, mine: m.fromPhone == p.myPhone, partnerAvatar: p.partnerAvatar));
        }
        return ListView(controller: _scroll, padding: const EdgeInsets.only(bottom: 12), children: items);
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
                    keyboardType: _systemKb ? TextInputType.multiline : TextInputType.none,
                    style: ts(17, FontWeight.w700, C.ink),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: 'Type a message...',
                      hintStyle: ts(17, FontWeight.w600, C.inkSoft),
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () => _insert('\u{1F60A}'),
                  child: const Icon(Icons.emoji_emotions_outlined, color: C.violet, size: 30),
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

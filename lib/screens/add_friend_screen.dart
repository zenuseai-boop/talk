import 'package:flutter/material.dart';
import '../services/account_service.dart';
import '../services/friends_service.dart';
import '../services/profile_store.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import '../widgets/mochi_avatar.dart';
import '../widgets/mochi_motion.dart';
import 'chat_screen.dart';
import 'my_qr_screen.dart';
import 'qr_scan_screen.dart';

/// Add a friend by @username or by scanning their QR (Telegram style).
class AddFriendScreen extends StatefulWidget {
  final String? initial;
  const AddFriendScreen({super.key, this.initial});
  @override
  State<AddFriendScreen> createState() => _AddFriendScreenState();
}

class _AddFriendScreenState extends State<AddFriendScreen> {
  final _ctrl = TextEditingController();
  Person? _found;
  String? _msg;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.initial != null) {
      _ctrl.text = widget.initial!;
      WidgetsBinding.instance.addPostFrameCallback((_) => _search());
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final u = AccountService.clean(_ctrl.text);
    FocusScope.of(context).unfocus();
    if (!AccountService.validUsername(u)) {
      setState(() {
        _found = null;
        _msg = 'Usernames are 3\u201324 letters, numbers or _ and start with a letter.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _msg = null;
      _found = null;
    });
    try {
      final p = await FriendsService.lookup(u).timeout(const Duration(seconds: 12));
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (p == null) {
          _msg = 'Nobody has the username @$u.';
        } else if (p.uid == ProfileStore.profile.uid) {
          _msg = 'That is you \u{1F604}';
        } else {
          _found = p;
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _msg = 'Could not search. Check your internet and try again.';
        });
      }
    }
  }

  Future<void> _scan() async {
    final u = await Navigator.of(context).push<String>(MochiPageRoute(builder: (_) => const QrScanScreen()));
    if (u != null && mounted) {
      _ctrl.text = u;
      _search();
    }
  }

  Future<void> _addAndChat() async {
    final p = _found;
    if (p == null) return;
    setState(() => _busy = true);
    try {
      if (!FriendsService.isFriend(p.uid)) await FriendsService.add(p);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MochiPageRoute(builder: (_) => ChatScreen(friend: p)));
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _msg = 'Could not add. Check your internet and try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MochiBg(
      asset: Bg.bokeh,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(22, 10, 22, 30), children: [
            Row(children: [
              GlassIconButton(icon: Icons.arrow_back_rounded, onTap: () => Navigator.of(context).pop()),
              const SizedBox(width: 14),
              Text('Add friend', style: ts(28, FontWeight.w900, Colors.white)),
            ]),
            const SizedBox(height: 20),
            Glass(
              radius: 30,
              blur: 0,
              fill: const Color(0xB3FFFFFF),
              padding: const EdgeInsets.only(left: 18, right: 6),
              child: Row(children: [
                Text('@', style: ts(20, FontWeight.w900, C.violet)),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    autocorrect: false,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _search(),
                    style: ts(18, FontWeight.w800, C.ink),
                    cursorColor: C.violet,
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: 'friend\u2019s username',
                      hintStyle: ts(17, FontWeight.w600, C.inkSoft.withOpacity(0.7)),
                    ),
                  ),
                ),
                GradientCircle(icon: Icons.search_rounded, size: 46, onTap: _search),
                const SizedBox(width: 4),
              ]),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: _action(Icons.qr_code_scanner_rounded, 'Scan QR', _scan)),
              const SizedBox(width: 12),
              Expanded(
                child: _action(Icons.qr_code_2_rounded, 'My QR',
                    () => Navigator.of(context).push(MochiPageRoute(builder: (_) => const MyQrScreen()))),
              ),
            ]),
            const SizedBox(height: 22),
            if (_busy) const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator(color: Colors.white))),
            if (_msg != null)
              Glass(
                radius: 22,
                blur: 0,
                fill: const Color(0xB3FFFFFF),
                padding: const EdgeInsets.all(16),
                child: Text(_msg!, style: ts(15, FontWeight.w700, C.ink)),
              ),
            if (_found != null) _resultCard(_found!),
          ]),
        ),
      ),
    );
  }

  Widget _action(IconData i, String t, VoidCallback onTap) => Squish(
        onTap: onTap,
        child: Glass(
          radius: 30,
          blur: 0,
          fill: const Color(0xCCFFFFFF),
          padding: const EdgeInsets.symmetric(vertical: 15),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(i, color: C.violetDeep, size: 24),
            const SizedBox(width: 8),
            Text(t, style: ts(16, FontWeight.w800, C.violetDeep)),
          ]),
        ),
      );

  Widget _resultCard(Person p) {
    final already = FriendsService.isFriend(p.uid);
    return MochiPop(
      animate: true,
      origin: Alignment.topCenter,
      child: Glass(
        radius: 30,
        blur: 0,
        fill: const Color(0xE6FFFFFF),
        padding: const EdgeInsets.all(22),
        child: Column(children: [
          MochiAvatar(kind: p.avatar, size: 92),
          const SizedBox(height: 12),
          Text(p.name, style: ts(24, FontWeight.w900, C.ink)),
          Text('@${p.username}', style: ts(16, FontWeight.w800, C.violet)),
          const SizedBox(height: 18),
          Squish(
            onTap: _busy ? null : _addAndChat,
            child: Container(
              height: 54,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(30)),
              child: Text(already ? 'Message' : 'Add & message', style: ts(17, FontWeight.w800, Colors.white)),
            ),
          ),
        ]),
      ),
    );
  }
}

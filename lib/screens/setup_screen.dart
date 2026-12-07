import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import '../models/message.dart';
import '../services/account_service.dart';
import '../services/sms_bridge.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import '../widgets/glass_field.dart';
import '../widgets/mochi_avatar.dart';
import '../widgets/mochi_motion.dart';
import 'home_shell.dart';

/// First run: pick a name + unique @username. SMS backup is optional.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});
  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _me = TextEditingController();
  final _user = TextEditingController();
  final _phone = TextEditingController();
  final _gw = TextEditingController();
  String _avatar = 'blue';
  String? _err;
  bool _busy = false;
  bool _sms = false; // optional section
  // null = unknown, true = free, false = taken / invalid
  bool? _free;
  String _hint = '';
  Timer? _deb;

  @override
  void dispose() {
    _deb?.cancel();
    super.dispose();
  }

  void _onUser(String v) {
    final u = AccountService.clean(v);
    _deb?.cancel();
    if (u.isEmpty) {
      setState(() {
        _free = null;
        _hint = '';
      });
      return;
    }
    if (!AccountService.validUsername(u)) {
      setState(() {
        _free = false;
        _hint = '3\u201324 characters: a\u2013z, 0\u20139, _ (start with a letter)';
      });
      return;
    }
    setState(() {
      _free = null;
      _hint = 'Checking...';
    });
    _deb = Timer(const Duration(milliseconds: 500), () async {
      try {
        final ok = await AccountService.isFree(u);
        if (!mounted || AccountService.clean(_user.text) != u) return;
        setState(() {
          _free = ok;
          _hint = ok ? '@$u is available' : '@$u is taken';
        });
      } catch (_) {
        if (mounted) setState(() => _hint = 'Could not check (internet?)');
      }
    });
  }

  Future<void> _go() async {
    final name = _me.text.trim();
    final u = AccountService.clean(_user.text);
    final phone = normPhone(_phone.text), gw = normPhone(_gw.text);
    if (name.isEmpty || !AccountService.validUsername(u)) {
      setState(() => _err = 'Enter your name and a valid username.');
      return;
    }
    if (_sms && ((phone.isNotEmpty && !phone.startsWith('+')) || (gw.isNotEmpty && !gw.startsWith('+')))) {
      setState(() => _err = 'Phone numbers use +country format (e.g. +95912345678), or leave SMS empty.');
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    final e = await AccountService.register(
      username: u,
      name: name,
      avatar: _avatar,
      phone: _sms ? phone : '',
      gateway: _sms ? gw : '',
    );
    if (!mounted) return;
    if (e != null) {
      setState(() {
        _busy = false;
        _err = e;
      });
      return;
    }
    if (_sms && Platform.isAndroid && phone.isNotEmpty) await SmsBridge.ensurePermissions();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MochiPageRoute(builder: (_) => const HomeShell()), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final hintColor = _free == true ? const Color(0xFF0B8A4B) : (_free == false ? const Color(0xFFB00044) : C.inkSoft);
    return MochiBg(
      asset: Bg.bokeh,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(22, 16, 22, 30), children: [
            Text('Create your profile', style: ts(32, FontWeight.w900, Colors.white)),
            const SizedBox(height: 4),
            Text('Friends find you by @username or QR code. No phone number needed.',
                style: ts(14.5, FontWeight.w600, Colors.white.withOpacity(0.9))),
            const SizedBox(height: 22),
            GlassField(controller: _me, label: 'Your name', icon: Icons.person_rounded),
            Glass(
              radius: 22,
              blur: 0,
              fill: const Color(0x80FFFFFF),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: TextField(
                controller: _user,
                autocorrect: false,
                onChanged: _onUser,
                style: ts(17, FontWeight.w700, C.ink),
                cursorColor: C.violet,
                decoration: InputDecoration(
                  border: InputBorder.none,
                  labelText: 'Username',
                  prefixText: '@',
                  labelStyle: ts(14, FontWeight.w700, C.inkSoft),
                  icon: const Icon(Icons.alternate_email_rounded, color: C.violet),
                ),
              ),
            ),
            if (_hint.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 0, 0),
                child: Text(_hint, style: ts(13.5, FontWeight.w800, hintColor)),
              ),
            const SizedBox(height: 16),
            Text('Your mochi', style: ts(15, FontWeight.w800, C.ink)),
            const SizedBox(height: 8),
            SizedBox(
              height: 66,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final k in MochiAvatar.kinds)
                  Squish(
                    onTap: () => setState(() => _avatar = k),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: _avatar == k ? 1 : 0.5,
                        child: MochiAvatar(kind: k, size: 58),
                      ),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 18),
            // ---- optional SMS backup
            Glass(
              radius: 24,
              blur: 0,
              fill: const Color(0x66FFFFFF),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeColor: C.violet,
                  title: Text('SMS backup (optional)', style: ts(16, FontWeight.w800, C.ink)),
                  subtitle: Text('Keep chatting by SMS when your internet drops. You can set it up later in Settings.',
                      style: ts(12.5, FontWeight.w600, C.inkSoft)),
                  value: _sms,
                  onChanged: (v) => setState(() => _sms = v),
                ),
                if (_sms) ...[
                  GlassField(controller: _phone, label: 'Your phone', hint: '+959...', icon: Icons.phone_android_rounded, keyboardType: TextInputType.phone),
                  GlassField(controller: _gw, label: 'SMS gateway number', hint: '+1...', icon: Icons.sms_rounded, keyboardType: TextInputType.phone),
                ],
              ]),
            ),
            if (_err != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_err!, style: ts(14, FontWeight.w700, const Color(0xFFB00044)))),
            const SizedBox(height: 22),
            Squish(
              onTap: _busy ? null : _go,
              depth: 0.05,
              child: Container(
                height: 60,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(40)),
                child: _busy
                    ? const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white))
                    : Text('Start chatting', style: ts(20, FontWeight.w800, Colors.white)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

import 'dart:io';
import 'package:flutter/material.dart';
import '../models/message.dart';
import '../services/profile_store.dart';
import '../services/sms_bridge.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import '../widgets/glass_field.dart';
import '../widgets/mochi_avatar.dart';
import 'home_shell.dart';

/// First-run pairing form (2 people only).
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});
  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _me = TextEditingController();
  final _myPhone = TextEditingController();
  final _pName = TextEditingController();
  final _pPhone = TextEditingController();
  final _gw = TextEditingController();
  String _avatar = 'blue';
  String? _err;

  @override
  void initState() {
    super.initState();
    final p = ProfileStore.profile;
    _me.text = p.myName;
    _myPhone.text = p.myPhone;
    _pName.text = p.partnerName;
    _pPhone.text = p.partnerPhone;
    _gw.text = p.gatewayPhone;
    _avatar = p.partnerAvatar;
  }

  Future<void> _go() async {
    final mp = normPhone(_myPhone.text), pp = normPhone(_pPhone.text), gw = normPhone(_gw.text);
    if (_me.text.trim().isEmpty || !mp.startsWith('+') || !pp.startsWith('+')) {
      setState(() => _err = 'Enter your name and both phone numbers in +country format (e.g. +95912345678).');
      return;
    }
    final p = ProfileStore.profile
      ..myName = _me.text.trim()
      ..myPhone = mp
      ..partnerName = _pName.text.trim().isEmpty ? 'Mochi Friend' : _pName.text.trim()
      ..partnerPhone = pp
      ..gatewayPhone = gw
      ..partnerAvatar = _avatar;
    await ProfileStore.save();
    if (Platform.isAndroid) await SmsBridge.ensurePermissions();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const HomeShell()), (_) => false);
    // keep p referenced for clarity
    assert(p.isComplete);
  }

  @override
  Widget build(BuildContext context) {
    return MochiBg(
      asset: Bg.bokeh,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(22, 16, 22, 30), children: [
            Text('Pair your chat', style: ts(32, FontWeight.w900, Colors.white)),
            const SizedBox(height: 4),
            Text('Only two people. Phone numbers are the identity and the SMS bridge key.',
                style: ts(14.5, FontWeight.w600, Colors.white.withOpacity(0.9))),
            const SizedBox(height: 22),
            GlassField(controller: _me, label: 'Your name', icon: Icons.person_rounded),
            GlassField(controller: _myPhone, label: 'Your phone', hint: '+959...', icon: Icons.phone_android_rounded, keyboardType: TextInputType.phone),
            GlassField(controller: _pName, label: 'Partner name', icon: Icons.favorite_rounded),
            GlassField(controller: _pPhone, label: 'Partner phone', hint: '+1...', icon: Icons.phone_rounded, keyboardType: TextInputType.phone),
            GlassField(controller: _gw, label: 'SMS gateway number (Twilio / relay phone)', hint: '+1...', icon: Icons.sms_rounded, keyboardType: TextInputType.phone),
            const SizedBox(height: 4),
            Text('Partner avatar', style: ts(15, FontWeight.w800, C.ink)),
            const SizedBox(height: 8),
            SizedBox(
              height: 62,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final k in MochiAvatar.kinds)
                  GestureDetector(
                    onTap: () => setState(() => _avatar = k),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Opacity(opacity: _avatar == k ? 1 : 0.55, child: MochiAvatar(kind: k, size: 56)),
                    ),
                  ),
              ]),
            ),
            if (_err != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_err!, style: ts(14, FontWeight.w700, const Color(0xFFB00044)))),
            const SizedBox(height: 22),
            GestureDetector(
              onTap: _go,
              child: Container(
                height: 60,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(40)),
                child: Text('Start chatting', style: ts(20, FontWeight.w800, Colors.white)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

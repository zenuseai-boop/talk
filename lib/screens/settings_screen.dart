import 'package:flutter/material.dart';
import '../models/message.dart';
import '../services/account_service.dart';
import '../services/connectivity_service.dart';
import '../services/profile_store.dart';
import '../services/sms_bridge.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import '../widgets/glass_field.dart';
import '../widgets/mochi_avatar.dart';
import '../widgets/mochi_motion.dart';
import 'my_qr_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _me = TextEditingController();
  final _phone = TextEditingController();
  final _gw = TextEditingController();
  late String _avatar;
  late bool _auto, _kb;

  @override
  void initState() {
    super.initState();
    final p = ProfileStore.profile;
    _me.text = p.myName;
    _phone.text = p.myPhone;
    _gw.text = p.gatewayPhone;
    _avatar = p.myAvatar;
    _auto = p.smsAutoSwitch;
    _kb = p.mochiKeyboard;
  }

  Future<void> _save() async {
    final phone = normPhone(_phone.text), gw = normPhone(_gw.text);
    if ((phone.isNotEmpty && !phone.startsWith('+')) || (gw.isNotEmpty && !gw.startsWith('+'))) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Phone numbers use +country format, or leave them empty.')));
      return;
    }
    ProfileStore.profile
      ..myName = _me.text.trim().isEmpty ? ProfileStore.profile.myName : _me.text.trim()
      ..myAvatar = _avatar
      ..myPhone = phone
      ..gatewayPhone = gw
      ..smsAutoSwitch = _auto
      ..mochiKeyboard = _kb;
    await ProfileStore.save();
    ConnectivityService.instance.refreshSettings();
    AccountService.syncProfile();
    if (phone.isNotEmpty) SmsBridge.ensurePermissions();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved')));
    }
  }

  Widget _switch(String t, String s, bool v, ValueChanged<bool> on) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        activeColor: C.violet,
        title: Text(t, style: ts(16.5, FontWeight.w800, C.ink)),
        subtitle: Text(s, style: ts(13, FontWeight.w600, C.inkSoft)),
        value: v,
        onChanged: on,
      );

  @override
  Widget build(BuildContext context) {
    final p = ProfileStore.profile;
    return SafeArea(
      bottom: false,
      child: ListView(padding: const EdgeInsets.fromLTRB(22, 14, 22, 130), children: [
        Text('Settings', style: ts(32, FontWeight.w900, Colors.white)),
        const SizedBox(height: 18),
        Squish(
          depth: 0.03,
          onTap: () => Navigator.of(context).push(MochiPageRoute(builder: (_) => const MyQrScreen())),
          child: Glass(
            radius: 26,
            blur: 0,
            fill: const Color(0xB3FFFFFF),
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              MochiAvatar(kind: _avatar, size: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.myName, style: ts(19, FontWeight.w900, C.ink)),
                  Text('@${p.username}', style: ts(15, FontWeight.w800, C.violet)),
                ]),
              ),
              const Icon(Icons.qr_code_2_rounded, color: C.violetDeep, size: 34),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        GlassField(controller: _me, label: 'Your name', icon: Icons.person_rounded),
        SizedBox(
          height: 62,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final k in MochiAvatar.kinds)
              Squish(
                onTap: () => setState(() => _avatar = k),
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: _avatar == k ? 1 : 0.5,
                    child: MochiAvatar(kind: k, size: 56),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 18),
        Text('SMS backup (optional)', style: ts(17, FontWeight.w900, Colors.white)),
        const SizedBox(height: 4),
        Text('Chat works without this. Fill it in only if you want messages to keep flowing by SMS when the internet is down.',
            style: ts(13, FontWeight.w600, Colors.white.withOpacity(0.9))),
        const SizedBox(height: 10),
        GlassField(controller: _phone, label: 'Your phone', hint: '+959...', icon: Icons.phone_android_rounded, keyboardType: TextInputType.phone),
        GlassField(controller: _gw, label: 'SMS gateway number', hint: '+1...', icon: Icons.sms_rounded, keyboardType: TextInputType.phone),
        Glass(
          radius: 26,
          blur: 0,
          fill: const Color(0xB3FFFFFF),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
          child: Column(children: [
            _switch('Auto switch to SMS', 'Use SMS when the internet is lost (needs the numbers above)', _auto, (v) => setState(() => _auto = v)),
            _switch('Mochi keyboard', 'In-app glass keyboard (English). Turn off for Burmese typing.', _kb, (v) => setState(() => _kb = v)),
          ]),
        ),
        const SizedBox(height: 22),
        Squish(
          onTap: _save,
          depth: 0.05,
          child: Container(
            height: 58,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(40)),
            child: Text('Save', style: ts(19, FontWeight.w800, Colors.white)),
          ),
        ),
      ]),
    );
  }
}

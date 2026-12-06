import 'package:flutter/material.dart';
import '../models/message.dart';
import '../services/connectivity_service.dart';
import '../services/profile_store.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import '../widgets/glass_field.dart';
import '../widgets/mochi_avatar.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _me = TextEditingController();
  final _pName = TextEditingController();
  final _gw = TextEditingController();
  late String _avatar;
  late bool _auto, _kb;

  @override
  void initState() {
    super.initState();
    final p = ProfileStore.profile;
    _me.text = p.myName;
    _pName.text = p.partnerName;
    _gw.text = p.gatewayPhone;
    _avatar = p.partnerAvatar;
    _auto = p.smsAutoSwitch;
    _kb = p.mochiKeyboard;
  }

  Future<void> _save() async {
    final p = ProfileStore.profile
      ..myName = _me.text.trim()
      ..partnerName = _pName.text.trim()
      ..gatewayPhone = normPhone(_gw.text)
      ..partnerAvatar = _avatar
      ..smsAutoSwitch = _auto
      ..mochiKeyboard = _kb;
    await ProfileStore.save();
    ConnectivityService.instance.refreshSettings();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved')));
    }
    assert(p.isComplete);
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
        GlassField(controller: _me, label: 'Your name', icon: Icons.person_rounded),
        GlassField(controller: _pName, label: 'Partner name', icon: Icons.favorite_rounded),
        GlassField(controller: _gw, label: 'SMS gateway number', icon: Icons.sms_rounded, keyboardType: TextInputType.phone),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text('Your phone: ${p.myPhone}   \u2022   Partner: ${p.partnerPhone}', style: ts(13, FontWeight.w700, C.inkSoft)),
        ),
        SizedBox(
          height: 62,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final k in MochiAvatar.kinds)
              GestureDetector(
                onTap: () => setState(() => _avatar = k),
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Opacity(opacity: _avatar == k ? 1 : 0.5, child: MochiAvatar(kind: k, size: 56)),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 14),
        Glass(
          radius: 26,
          fill: const Color(0x80FFFFFF),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
          child: Column(children: [
            _switch('Auto switch to SMS', 'Use SMS when the internet is lost', _auto, (v) => setState(() => _auto = v)),
            _switch('Mochi keyboard', 'In-app glass keyboard (English). Turn off for Burmese typing.', _kb, (v) => setState(() => _kb = v)),
          ]),
        ),
        const SizedBox(height: 22),
        GestureDetector(
          onTap: _save,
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

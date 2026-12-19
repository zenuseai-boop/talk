import 'dart:io';
import 'package:flutter/material.dart';
import '../models/message.dart';
import '../services/connectivity_service.dart';
import '../services/presence_service.dart';
import '../services/profile_store.dart';
import '../services/sms_bridge.dart';

/// Hybrid Internet + SMS-to-Internet Bridge Pairing Screen (accessible from Settings -> Account / Devices).
class BridgeSetupScreen extends StatefulWidget {
  const BridgeSetupScreen({super.key});

  @override
  State<BridgeSetupScreen> createState() => _BridgeSetupScreenState();
}

class _BridgeSetupScreenState extends State<BridgeSetupScreen> {
  final _nameCtrl = TextEditingController();
  final _myPhoneCtrl = TextEditingController();
  final _partnerNameCtrl = TextEditingController();
  final _partnerPhoneCtrl = TextEditingController();
  final _gatewayCtrl = TextEditingController();
  bool _smsAutoSwitch = true;
  String? _statusMsg;

  @override
  void initState() {
    super.initState();
    final p = ProfileStore.profile;
    _nameCtrl.text = p.myName.isEmpty ? 'Zen' : p.myName;
    _myPhoneCtrl.text = p.myPhone;
    _partnerNameCtrl.text = p.partnerName.isEmpty ? 'Mochi Friend' : p.partnerName;
    _partnerPhoneCtrl.text = p.partnerPhone;
    _gatewayCtrl.text = p.gatewayPhone;
    _smsAutoSwitch = p.smsAutoSwitch;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _myPhoneCtrl.dispose();
    _partnerNameCtrl.dispose();
    _partnerPhoneCtrl.dispose();
    _gatewayCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final mp = normPhone(_myPhoneCtrl.text);
    final pp = normPhone(_partnerPhoneCtrl.text);
    final gw = normPhone(_gatewayCtrl.text);
    if (_nameCtrl.text.trim().isEmpty || !mp.startsWith('+') || !pp.startsWith('+')) {
      setState(() => _statusMsg = 'Enter your name and both phone numbers in +country format (e.g. +95912345678).');
      return;
    }
    ProfileStore.profile
      ..myName = _nameCtrl.text.trim()
      ..myPhone = mp
      ..partnerName = _partnerNameCtrl.text.trim().isEmpty ? 'Mochi Friend' : _partnerNameCtrl.text.trim()
      ..partnerPhone = pp
      ..gatewayPhone = gw
      ..smsAutoSwitch = _smsAutoSwitch;
    await ProfileStore.save();
    ConnectivityService.instance.refreshSettings();
    if (Platform.isAndroid) {
      await SmsBridge.ensurePermissions();
    }
    await PresenceService.instance.start();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Hybrid Internet + SMS Bridge settings saved')),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final online = ConnectivityService.instance.online;
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0B0818) : const Color(0xFFF6F4FC),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('Hybrid SMS & Cloud Bridge', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                color: isDark ? const Color(0xFF1A152C) : Colors.white,
                border: Border.all(color: isDark ? const Color(0xFF2F2848) : const Color(0xFFE4DDF6)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: online ? const Color(0xFF34D399) : const Color(0xFFF59E0B),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      online
                          ? 'Internet Online · Firestore & Push active (SMS fallback ready)'
                          : 'Offline · SMS Bridge mode ready',
                      style: TextStyle(
                        fontSize: 12.6,
                        fontWeight: FontWeight.w600,
                        color: isDark ? const Color(0xFFE4DCFA) : const Color(0xFF342758),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _field(_nameCtrl, 'Your Display Name', 'Zen', isDark),
            _field(_myPhoneCtrl, 'Your Phone (E.164)', '+959xxxxxxxxx', isDark, phone: true),
            _field(_partnerNameCtrl, 'Partner Name', 'Mochi Friend', isDark),
            _field(_partnerPhoneCtrl, 'Partner Phone (E.164)', '+8210xxxxxxxx', isDark, phone: true),
            _field(_gatewayCtrl, 'SMS Gateway / Relay Number', '+1555xxxxxxx', isDark, phone: true),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Auto-switch to SMS when offline', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              subtitle: const Text('Automatically sends #APPMSG# via Android SMS Bridge if internet drops'),
              value: _smsAutoSwitch,
              onChanged: (v) => setState(() => _smsAutoSwitch = v),
            ),
            if (_statusMsg != null) ...[
              const SizedBox(height: 8),
              Text(_statusMsg!, style: const TextStyle(color: Color(0xFFE11D48), fontSize: 12.6, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 18),
            SizedBox(
              height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF7B46FA),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                onPressed: _save,
                child: const Text('Save Bridge Configuration', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String label, String hint, bool isDark, {bool phone = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        keyboardType: phone ? TextInputType.phone : TextInputType.text,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          filled: true,
          fillColor: isDark ? const Color(0xFF1A152C) : Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
        ),
      ),
    );
  }
}

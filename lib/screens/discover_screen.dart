import 'dart:io';
import 'package:flutter/material.dart';
import '../services/connectivity_service.dart';
import '../services/profile_store.dart';
import '../services/sms_bridge.dart';
import '../theme.dart';
import '../widgets/glass.dart';

/// "Discover" tab = live status of the Internet <-> SMS bridge.
class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});
  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  bool _perm = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final v = await SmsBridge.hasSmsPermission();
    if (mounted) setState(() => _perm = v);
  }

  Widget _row(IconData i, String t, String s, {Color? c, Widget? trailing}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Icon(i, color: c ?? C.violet, size: 28),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: ts(16.5, FontWeight.w800, C.ink)),
            Text(s, style: ts(13.5, FontWeight.w600, C.inkSoft)),
          ])),
          if (trailing != null) trailing,
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final c = ConnectivityService.instance;
    final p = ProfileStore.profile;
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: c,
        builder: (_, __) => ListView(padding: const EdgeInsets.fromLTRB(22, 14, 22, 130), children: [
          Text('Discover', style: ts(32, FontWeight.w900, Colors.white)),
          const SizedBox(height: 18),
          Glass(
            radius: 28,
            fill: const Color(0x80FFFFFF),
            padding: const EdgeInsets.all(18),
            child: Column(children: [
              _row(c.online ? Icons.wifi_rounded : Icons.wifi_off_rounded, 'Connection',
                  c.online ? 'Internet reachable \u2013 real-time mode' : (c.smsMode ? 'No internet \u2013 SMS bridge mode' : 'No internet \u2013 auto switch is off'),
                  c: c.online ? C.online : const Color(0xFFE08A00)),
              const Divider(),
              _row(Icons.sms_rounded, 'SMS gateway', p.gatewayPhone.isEmpty ? 'Not set \u2013 optional (Settings)' : p.gatewayPhone),
              const Divider(),
              if (Platform.isAndroid)
                _row(Icons.sim_card_rounded, 'SMS permission', _perm ? 'Granted' : 'Needed to send/receive offline',
                    c: _perm ? C.online : const Color(0xFFE08A00),
                    trailing: _perm
                        ? null
                        : TextButton(onPressed: () async { await SmsBridge.ensurePermissions(); _refresh(); }, child: const Text('Grant')))
              else
                _row(Icons.phone_iphone_rounded, 'iOS fallback', 'Offline sends open the SMS composer; you press Send.'),
            ]),
          ),
          const SizedBox(height: 16),
          Glass(
            radius: 28,
            fill: const Color(0x66FFFFFF),
            padding: const EdgeInsets.all(18),
            child: Text(
              'Android offline \u2192 SMS \u2192 gateway \u2192 server \u2192 push to iOS.\n'
              'iOS online \u2192 server \u2192 (Android not reachable) \u2192 SMS \u2192 Android receiver.',
              style: ts(14, FontWeight.w700, C.ink, h: 1.4),
            ),
          ),
        ]),
      ),
    );
  }
}

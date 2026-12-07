import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../services/account_service.dart';
import '../services/profile_store.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import '../widgets/mochi_avatar.dart';
import '../widgets/mochi_motion.dart';
import 'add_friend_screen.dart';
import 'qr_scan_screen.dart';

class MyQrScreen extends StatelessWidget {
  const MyQrScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = ProfileStore.profile;
    return MochiBg(
      asset: Bg.bokeh,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(22, 10, 22, 30), children: [
            Row(children: [
              GlassIconButton(icon: Icons.arrow_back_rounded, onTap: () => Navigator.of(context).pop()),
              const SizedBox(width: 14),
              Text('My QR', style: ts(28, FontWeight.w900, Colors.white)),
            ]),
            const SizedBox(height: 22),
            Glass(
              radius: 34,
              blur: 0,
              fill: const Color(0xE6FFFFFF),
              padding: const EdgeInsets.fromLTRB(22, 26, 22, 24),
              child: Column(children: [
                MochiAvatar(kind: p.myAvatar, size: 84),
                const SizedBox(height: 10),
                Text(p.myName, style: ts(24, FontWeight.w900, C.ink)),
                Text('@${p.username}', style: ts(17, FontWeight.w800, C.violet)),
                const SizedBox(height: 18),
                QrImageView(
                  data: AccountService.qrData(p.username),
                  size: 230,
                  padding: EdgeInsets.zero,
                  backgroundColor: Colors.transparent,
                  eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.circle, color: C.violetDeep),
                  dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.circle, color: C.ink),
                ),
                const SizedBox(height: 12),
                Text('Friends scan this to add you', style: ts(14, FontWeight.w700, C.inkSoft)),
              ]),
            ),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(
                child: Squish(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: '@${p.username}'));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Username copied')));
                  },
                  child: _btn(Icons.copy_rounded, 'Copy username', false),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Squish(
                  onTap: () async {
                    final u = await Navigator.of(context).push<String>(MochiPageRoute(builder: (_) => const QrScanScreen()));
                    if (u != null && context.mounted) {
                      Navigator.of(context).push(MochiPageRoute(builder: (_) => AddFriendScreen(initial: u)));
                    }
                  },
                  child: _btn(Icons.qr_code_scanner_rounded, 'Scan QR', true),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _btn(IconData i, String t, bool dark) => Container(
        height: 54,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: dark ? Colors.black : const Color(0xCCFFFFFF),
          borderRadius: BorderRadius.circular(30),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, color: dark ? Colors.white : C.violetDeep, size: 22),
          const SizedBox(width: 8),
          Text(t, style: ts(16, FontWeight.w800, dark ? Colors.white : C.violetDeep)),
        ]),
      );
}

import 'package:flutter/material.dart';
import '../services/presence_service.dart';
import '../services/profile_store.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import '../widgets/mochi_avatar.dart';
import 'chat_screen.dart';
import 'home_shell.dart';

class ContactsScreen extends StatelessWidget {
  const ContactsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = ProfileStore.profile;
    return SafeArea(
      bottom: false,
      child: ListView(padding: const EdgeInsets.fromLTRB(22, 14, 22, 130), children: [
        Text('Contacts', style: ts(32, FontWeight.w900, Colors.white)),
        const SizedBox(height: 22),
        StreamBuilder<PartnerStatus>(
          stream: PresenceService.instance.watchPartner(),
          builder: (_, st) {
            final online = st.data?.online ?? false;
            return Glass(
              radius: 30,
              fill: const Color(0x80FFFFFF),
              padding: const EdgeInsets.all(22),
              child: Column(children: [
                MochiAvatar(kind: p.partnerAvatar, size: 96, online: online),
                const SizedBox(height: 14),
                Text(p.partnerName, style: ts(24, FontWeight.w900, C.ink)),
                const SizedBox(height: 4),
                Text(p.partnerPhone, style: ts(16, FontWeight.w700, C.inkSoft)),
                const SizedBox(height: 4),
                Text(online ? 'Online' : 'Offline', style: ts(15, FontWeight.w800, online ? C.online : C.inkSoft)),
                const SizedBox(height: 18),
                Row(children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChatScreen())),
                      child: Container(
                        height: 52,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(30)),
                        child: Text('Message', style: ts(17, FontWeight.w800, Colors.white)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  GlassIconButton(icon: Icons.edit_rounded, color: C.violetDeep, onTap: () => HomeShell.tab.value = 3),
                ]),
              ]),
            );
          },
        ),
      ]),
    );
  }
}

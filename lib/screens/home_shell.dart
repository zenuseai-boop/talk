import 'package:flutter/material.dart';
import '../services/account_service.dart';
import '../services/chat_repository.dart';
import '../services/connectivity_service.dart';
import '../services/friends_service.dart';
import '../services/presence_service.dart';
import '../widgets/glass.dart';
import '../widgets/glass_nav.dart';
import '../widgets/mochi_motion.dart';
import 'chats_screen.dart';
import 'contacts_screen.dart';
import 'discover_screen.dart';
import 'settings_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  /// 0 Chats, 1 Contacts, 2 Discover, 3 Settings (other screens may set it).
  static final ValueNotifier<int> tab = ValueNotifier<int>(0);

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HomeShell1.setTab = (i) => HomeShell.tab.value = i;
    ConnectivityService.instance.start();
    ChatRepository.instance.startSmsListener();
    _boot();
  }

  Future<void> _boot() async {
    try {
      await AccountService.ensureAuth();
    } catch (_) {}
    FriendsService.start();
    ChatRepository.instance.startSummaries();
    PresenceService.instance.start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final fg = state == AppLifecycleState.resumed;
    PresenceService.instance.setForeground(fg);
    if (fg) {
      ConnectivityService.instance.probe();
      ChatRepository.instance.drainSmsInbox();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MochiBg(
      asset: Bg.bokeh,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBody: true,
        body: Stack(children: [
          // decorative mochis peeking behind the glass nav bar (they breathe)
          Positioned(
              left: -60,
              bottom: -30,
              child: IgnorePointer(child: MochiBreath(child: Image.asset('assets/mochi/sprite_peach.png', width: 220)))),
          Positioned(
              right: -50,
              bottom: -20,
              child: IgnorePointer(
                  child: MochiBreath(
                      period: const Duration(milliseconds: 3100),
                      child: Image.asset('assets/mochi/sprite_lime.png', width: 230)))),
          ValueListenableBuilder<int>(
            valueListenable: HomeShell.tab,
            builder: (_, i, __) => IndexedStack(index: i, children: const [
              ChatsScreen(),
              ContactsScreen(),
              DiscoverScreen(),
              SettingsScreen(),
            ]),
          ),
        ]),
        bottomNavigationBar: ValueListenableBuilder<int>(
          valueListenable: HomeShell.tab,
          builder: (_, i, __) => GlassNav(items: mainNav, index: i, onTap: (v) => HomeShell.tab.value = v),
        ),
      ),
    );
  }
}

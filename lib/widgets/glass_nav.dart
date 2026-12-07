import 'package:flutter/material.dart';
import '../theme.dart';
import 'glass.dart';
import 'mochi_motion.dart';

class NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  const NavItem(this.icon, this.activeIcon, this.label);
}

/// Floating glass tab bar. The selected item sits on a brighter glass blob.
class GlassNav extends StatelessWidget {
  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onTap;
  const GlassNav({super.key, required this.items, required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 0, 14, MediaQuery.of(context).padding.bottom + 10),
      child: Glass(
        radius: 34,
        blur: 22,
        fill: const Color(0x80FFFFFF),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Row(
          children: List.generate(items.length, (i) {
            final sel = i == index;
            final it = items[i];
            return Expanded(
              child: Squish(
                onTap: () => onTap(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(26),
                    color: sel ? Colors.white.withOpacity(0.55) : Colors.transparent,
                    border: sel ? Border.all(color: Colors.white.withOpacity(0.9), width: 1.2) : null,
                  ),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    // selected icon bounces like a mochi
                    TweenAnimationBuilder<double>(
                      key: ValueKey(sel),
                      tween: Tween(begin: sel ? 0.6 : 1.0, end: 1.0),
                      duration: const Duration(milliseconds: 650),
                      curve: Curves.elasticOut,
                      builder: (_, v, child) => Transform.scale(scale: v, child: child),
                      child: Icon(sel ? it.activeIcon : it.icon, size: 30, color: sel ? C.violet : C.inkSoft),
                    ),
                    const SizedBox(height: 3),
                    Text(it.label,
                        style: ts(12.5, sel ? FontWeight.w800 : FontWeight.w600, sel ? C.violet : C.inkSoft)),
                  ]),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

const mainNav = [
  NavItem(Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, 'Chats'),
  NavItem(Icons.people_outline_rounded, Icons.people_rounded, 'Contacts'),
  NavItem(Icons.explore_outlined, Icons.explore_rounded, 'Discover'),
  NavItem(Icons.settings_outlined, Icons.settings_rounded, 'Settings'),
];

const mediaNav = [
  NavItem(Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, 'Chats'),
  NavItem(Icons.people_outline_rounded, Icons.people_rounded, 'Contacts'),
  NavItem(Icons.photo_library_outlined, Icons.photo_library_rounded, 'Media'),
  NavItem(Icons.folder_outlined, Icons.folder_rounded, 'Files'),
  NavItem(Icons.settings_outlined, Icons.settings_rounded, 'Settings'),
];

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/profile_store.dart';
import '../theme.dart';
import 'mochi_emoji.dart';

/// The app's own emoji picker (replaces the old in-app keyboard).
/// Tabs: Recent | Mochi | Stickers | Items.  Bottom bar jumps between the
/// Mochi categories.  Tapping an emoji calls [onPick]; the backspace key
/// deletes the character before the caret.
class MochiEmojiPanel extends StatefulWidget {
  final double height;
  final void Function(MochiEmoji) onPick;
  final VoidCallback onBackspace;
  const MochiEmojiPanel({super.key, required this.height, required this.onPick, required this.onBackspace});

  @override
  State<MochiEmojiPanel> createState() => _MochiEmojiPanelState();
}

class _MochiEmojiPanelState extends State<MochiEmojiPanel> {
  static const _recentKey = 'recentMochi';
  static const _mochiCats = ['smileys', 'love', 'sad', 'angry', 'sleepy', 'surprised', 'cool', 'actions'];
  static const _catIcons = <String, IconData>{
    'smileys': Icons.emoji_emotions_outlined,
    'love': Icons.favorite_border_rounded,
    'sad': Icons.water_drop_outlined,
    'angry': Icons.local_fire_department_outlined,
    'sleepy': Icons.bedtime_outlined,
    'surprised': Icons.priority_high_rounded,
    'cool': Icons.headphones_outlined,
    'actions': Icons.card_giftcard_rounded,
  };

  int _tab = 1;
  String _cat = 'smileys';
  List<String> _recent = [];
  final _keys = {for (final c in _mochiCats) c: GlobalKey()};

  @override
  void initState() {
    super.initState();
    _recent = ProfileStore.prefs.getStringList(_recentKey) ?? [];
  }

  void _pick(MochiEmoji e) {
    HapticFeedback.selectionClick();
    widget.onPick(e);
    _recent
      ..remove(e.id)
      ..insert(0, e.id);
    if (_recent.length > 20) _recent = _recent.sublist(0, 20);
    ProfileStore.prefs.setStringList(_recentKey, _recent);
    if (_tab == 0) setState(() {});
  }

  void _jump(String cat) {
    setState(() => _cat = cat);
    final ctx = _keys[cat]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    return Container(
      height: widget.height + bottom,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xF5F6EEFF), Color(0xFFE4DBFF)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        border: Border.all(color: Colors.white.withOpacity(0.85), width: 1.2),
        boxShadow: const [BoxShadow(color: Color(0x337B4DFF), blurRadius: 18, offset: Offset(0, -4))],
      ),
      padding: EdgeInsets.fromLTRB(14, 8, 14, bottom + 8),
      child: Column(children: [
        Container(
          width: 42,
          height: 5,
          decoration: BoxDecoration(color: C.violet.withOpacity(0.28), borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(height: 4),
        _tabs(),
        const SizedBox(height: 6),
        _header(),
        const SizedBox(height: 4),
        Expanded(child: _body()),
        if (_tab == 1) ...[const SizedBox(height: 6), _catBar()],
      ]),
    );
  }

  // ------------------------------------------------------------------ tabs
  Widget _tabs() {
    Widget t(int i, IconData ic) => Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _tab = i),
            child: Container(
              height: 42,
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: _tab == i ? C.violetDeep : Colors.transparent, width: 2.4)),
              ),
              child: Icon(ic, size: 28, color: _tab == i ? C.violetDeep : C.violet.withOpacity(0.75)),
            ),
          ),
        );
    return Row(children: [
      t(0, Icons.access_time_rounded),
      t(1, Icons.emoji_emotions_outlined),
      t(2, Icons.sticky_note_2_outlined),
      t(3, Icons.star_outline_rounded),
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onBackspace,
        onLongPress: () {
          // hold = keep deleting a few characters
          for (var i = 0; i < 4; i++) {
            widget.onBackspace();
          }
        },
        child: const SizedBox(width: 52, height: 42, child: Icon(Icons.backspace_outlined, size: 26, color: C.violetDeep)),
      ),
    ]);
  }

  Widget _header() {
    const titles = ['Recent', 'Mochi Emoji', 'Stickers', 'Items & Symbols'];
    return Row(children: [
      if (_tab == 1) ...[
        SizedBox(width: 30, height: 30, child: MochiEmojiView(MochiEmojis.byId('happy'))),
        const SizedBox(width: 8),
      ],
      Expanded(child: Text(titles[_tab], style: ts(18, FontWeight.w900, C.ink))),
      if (_tab == 1)
        GestureDetector(
          onTap: () => setState(() => _tab = 2),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.55),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withOpacity(0.9)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('Stickers', style: ts(14.5, FontWeight.w800, C.violetDeep)),
              const Icon(Icons.chevron_right_rounded, size: 20, color: C.violetDeep),
            ]),
          ),
        ),
    ]);
  }

  // ---------------------------------------------------------------- bodies
  Widget _body() {
    switch (_tab) {
      case 0:
        final list = _recent.map(MochiEmojis.byId).toList();
        if (list.isEmpty) {
          return Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(width: 64, height: 64, child: MochiEmojiView(MochiEmojis.byId('zzz'))),
              const SizedBox(height: 6),
              Text('Nothing here yet.\nTap a mochi to start!', textAlign: TextAlign.center, style: ts(15, FontWeight.w700, C.inkSoft)),
            ]),
          );
        }
        return SingleChildScrollView(child: _grid(list, 5));
      case 1:
        return SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final c in _mochiCats) ...[
              Padding(
                key: _keys[c],
                padding: const EdgeInsets.fromLTRB(4, 8, 0, 2),
                child: Text(MochiEmojis.cats.firstWhere((x) => x[0] == c)[1], style: ts(14.5, FontWeight.w800, C.inkSoft)),
              ),
              _grid(MochiEmojis.inCat(c), 5),
            ],
            const SizedBox(height: 8),
          ]),
        );
      case 2:
        return SingleChildScrollView(child: _grid(MochiEmojis.inCat('stickers'), 3));
      default:
        return SingleChildScrollView(child: _grid(MochiEmojis.inCat('items'), 5));
    }
  }

  Widget _grid(List<MochiEmoji> list, int cols) => GridView.count(
        crossAxisCount: cols,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [for (final e in list) _Cell(e: e, onTap: () => _pick(e))],
      );

  Widget _catBar() => Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.5),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: Colors.white.withOpacity(0.85)),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (final c in _mochiCats)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _jump(c),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 40,
                height: 38,
                decoration: BoxDecoration(
                  color: _cat == c ? C.violet.withOpacity(0.2) : Colors.transparent,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(_catIcons[c], size: 24, color: _cat == c ? C.violetDeep : C.violet.withOpacity(0.8)),
              ),
            ),
        ]),
      );
}

class _Cell extends StatefulWidget {
  final MochiEmoji e;
  final VoidCallback onTap;
  const _Cell({required this.e, required this.onTap});
  @override
  State<_Cell> createState() => _CellState();
}

class _CellState extends State<_Cell> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? 0.84 : 1,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: Padding(padding: const EdgeInsets.all(3), child: MochiEmojiView(widget.e)),
      ),
    );
  }
}

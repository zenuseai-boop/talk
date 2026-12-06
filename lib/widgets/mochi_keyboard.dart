import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme.dart';
import 'glass.dart';

/// In-app glass keyboard (mock-up image 5). Works for English typing;
/// the grid button on the toolbar switches to the system keyboard
/// (needed for Burmese and other languages).
class MochiKeyboard extends StatefulWidget {
  final void Function(String) onText;
  final VoidCallback onBackspace;
  final VoidCallback onEnter;
  final VoidCallback onSwitchToSystem;
  const MochiKeyboard({
    super.key,
    required this.onText,
    required this.onBackspace,
    required this.onEnter,
    required this.onSwitchToSystem,
  });

  @override
  State<MochiKeyboard> createState() => _MochiKeyboardState();
}

class _MochiKeyboardState extends State<MochiKeyboard> {
  bool shift = false;
  bool caps = false;
  bool symbols = false;
  bool emoji = false;

  static const r1 = ['Q', 'W', 'E', 'R', 'T', 'Y', 'U', 'I', 'O', 'P'];
  static const r2 = ['A', 'S', 'D', 'F', 'G', 'H', 'J', 'K', 'L'];
  static const r3 = ['Z', 'X', 'C', 'V', 'B', 'N', 'M'];
  static const s1 = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'];
  static const s2 = ['@', '#', '\$', '%', '&', '-', '+', '(', ')'];
  static const s3 = ['*', '"', '\'', ':', ';', '!', '?'];
  static const emojis = [
    '😀','😂','🥹','😍','🥰','😘','😊','😉','😎','🤗','🤔','😴','😭','😡','👍','👋',
    '🙏','👏','💜','💕','💖','✨','🔥','🎉','🌸','🍑','🍓','🌙','⭐','☁️','🐱','🍡',
  ];

  void _type(String s) {
    HapticFeedback.selectionClick();
    final out = (!symbols && !(shift || caps)) ? s.toLowerCase() : s;
    widget.onText(out);
    if (shift && !caps) setState(() => shift = false);
  }

  Widget _key(String label, {double flex = 1, VoidCallback? onTap, Gradient? gradient, Widget? child, double fs = 26}) {
    return Expanded(
      flex: (flex * 10).round(),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap ?? () => _type(label),
          child: Glass(
            radius: 14,
            blur: 6,
            height: 54,
            gradient: gradient,
            fill: const Color(0x73FFFFFF),
            child: Center(child: child ?? Text(_label(label), style: ts(fs, FontWeight.w700, C.ink))),
          ),
        ),
      ),
    );
  }

  String _label(String l) => (!symbols && !(shift || caps)) ? l.toLowerCase() : l;

  Widget _row(List<String> keys, {double pad = 0}) => Padding(
        padding: EdgeInsets.symmetric(horizontal: pad),
        child: Row(children: keys.map((k) => _key(k)).toList()),
      );

  static const _gBlue = LinearGradient(colors: [Color(0xCC8FD3FF), Color(0xCCF3A6FF)]);
  static const _gPink = LinearGradient(colors: [Color(0xCCFFB0F0), Color(0xCCA3C4FF)]);
  static const _gViolet = LinearGradient(colors: [Color(0xCCB6A0FF), Color(0xCCFFB8F4)]);

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFFA78BFA), Color(0xFFD3C0FB), Color(0xFFC9D6FB)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      padding: EdgeInsets.fromLTRB(6, 8, 6, bottom + 6),
      child: Stack(children: [
        Positioned(left: -30, bottom: -28, child: Image.asset('assets/mochi/sprite_peach.png', width: 96)),
        Positioned(right: -30, bottom: -28, child: Image.asset('assets/mochi/sprite_lime.png', width: 96)),
        Column(mainAxisSize: MainAxisSize.min, children: [
          _toolbar(),
          const SizedBox(height: 4),
          if (emoji) _emojiGrid() else ..._letters(),
          _bottomRow(),
        ]),
      ]),
    );
  }

  Widget _toolbar() {
    Widget ic(IconData i, {VoidCallback? onTap}) =>
        GestureDetector(onTap: onTap, child: Icon(i, size: 28, color: C.violetDeep));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        GestureDetector(
          onTap: widget.onSwitchToSystem,
          child: Glass(
              radius: 16,
              fill: const Color(0x66FFFFFF),
              padding: const EdgeInsets.all(7),
              child: const Icon(Icons.grid_view_rounded, size: 26, color: C.violetDeep)),
        ),
        ic(Icons.emoji_emotions_outlined, onTap: () => setState(() => emoji = !emoji)),
        ic(Icons.gif_box_outlined),
        ic(Icons.content_paste_rounded, onTap: () async {
          final d = await Clipboard.getData('text/plain');
          if (d?.text != null) widget.onText(d!.text!);
        }),
        ic(Icons.settings_outlined, onTap: widget.onSwitchToSystem),
        Container(width: 2, height: 30, color: Colors.white.withOpacity(0.6)),
        ic(Icons.mic_none_rounded),
      ]),
    );
  }

  List<Widget> _letters() {
    final a = symbols ? s1 : r1, b = symbols ? s2 : r2, c = symbols ? s3 : r3;
    return [
      _row(a),
      _row(b, pad: 14),
      Row(children: [
        _key('', flex: 1.5, gradient: _gBlue, onTap: () => setState(() {
              if (symbols) return;
              if (shift) {
                caps = !caps;
                shift = caps;
              } else {
                shift = true;
              }
            }),
            child: Icon(caps ? Icons.keyboard_capslock_rounded : Icons.arrow_upward_rounded,
                size: 30, color: (shift || caps) ? C.violet : C.violetDeep)),
        ...c.map((k) => _key(k)),
        _key('', flex: 1.5, gradient: _gViolet, onTap: widget.onBackspace,
            child: const Icon(Icons.backspace_outlined, size: 26, color: C.violetDeep)),
      ]),
    ];
  }

  Widget _emojiGrid() => SizedBox(
        height: 3 * 57,
        child: GridView.count(
          crossAxisCount: 8,
          padding: EdgeInsets.zero,
          children: emojis
              .map((e) => GestureDetector(
                    onTap: () => widget.onText(e),
                    child: Center(child: Text(e, style: const TextStyle(fontSize: 28))),
                  ))
              .toList(),
        ),
      );

  Widget _bottomRow() => Row(children: [
        _key('', flex: 1.5, gradient: _gPink, onTap: () => setState(() {
              symbols = !symbols;
              emoji = false;
            }),
            child: Text(symbols ? 'ABC' : '?123', style: ts(19, FontWeight.w800, C.violet))),
        _key('', onTap: () => setState(() => emoji = !emoji),
            child: const Icon(Icons.emoji_emotions_outlined, size: 28, color: C.violetDeep)),
        _key(',', fs: 24),
        Expanded(
          flex: 40,
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: GestureDetector(
              onTap: () => widget.onText(' '),
              child: Glass(
                radius: 16,
                blur: 6,
                height: 54,
                fill: const Color(0x73FFFFFF),
                child: ClipRect(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Transform.translate(
                      offset: const Offset(0, 18),
                      child: Image.asset('assets/mochi/av_blue.png', width: 78, height: 54, fit: BoxFit.cover),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        _key('.', fs: 24),
        _key('', flex: 1.5, gradient: _gBlue, onTap: widget.onEnter,
            child: const Icon(Icons.keyboard_return_rounded, size: 28, color: C.violetDeep)),
      ]);
}

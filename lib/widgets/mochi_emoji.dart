import 'dart:math' as math;
import 'package:flutter/material.dart';

/// One mochi emoji = a small recipe (body colour + eyes + mouth + extras)
/// that is DRAWN by [MochiEmojiView]. No image files, so it is sharp at every
/// size and can be recoloured / extended freely.
///
/// On the wire / in the database an emoji is ONE private-use character
/// (U+E000 + its position in [MochiEmojis.all]).  => 1 char per emoji in the
/// text field, SMS friendly, and old messages keep working.
/// RULE: only ever APPEND to [MochiEmojis.all], never reorder or delete.
class MochiEmoji {
  final String id;
  final String cat;
  final String body; // palette key, '' = symbol only (no mochi body)
  final String eyes; // one style, or "left|right"
  final String mouth;
  final List<String> extras;
  final double blush;
  final double squash; // 1 = normal, <1 = flattened (sleeping sticker)
  const MochiEmoji(
    this.id,
    this.cat, {
    this.body = 'blue',
    this.eyes = 'dot',
    this.mouth = 'smile',
    this.extras = const [],
    this.blush = 0.55,
    this.squash = 1,
  });
  bool get isSymbol => body.isEmpty;
}

class MochiEmojis {
  static const base = 0xE000;

  /// (key, label) in display order.
  static const cats = <List<String>>[
    ['smileys', 'Smileys'],
    ['love', 'Love'],
    ['sad', 'Sad & Cry'],
    ['angry', 'Angry'],
    ['sleepy', 'Sleepy & Tired'],
    ['surprised', 'Surprised'],
    ['cool', 'Cool & Fun'],
    ['actions', 'Actions'],
    ['items', 'Items & Symbols'],
    ['stickers', 'Stickers'],
  ];

  // ---- APPEND ONLY (the index is part of the message format) -------------
  static const all = <MochiEmoji>[
    // smileys
    MochiEmoji('happy', 'smileys', eyes: 'arcUp', mouth: 'smile'),
    MochiEmoji('joy', 'smileys', eyes: 'arcUp', mouth: 'bigOpen', extras: ['tearJoy']),
    MochiEmoji('laugh', 'smileys', eyes: 'squint', mouth: 'bigOpen', extras: ['shine']),
    MochiEmoji('loved', 'smileys', body: 'violet', eyes: 'arcUp', mouth: 'smile', extras: ['hearts']),
    MochiEmoji('glow', 'smileys', body: 'pink', eyes: 'arcDown', mouth: 'smile', blush: 0.95),
    MochiEmoji('calm', 'smileys', eyes: 'arcDown', mouth: 'cat'),
    MochiEmoji('wink', 'smileys', eyes: 'dot|arcUp', mouth: 'tongue'),
    MochiEmoji('content', 'smileys', eyes: 'arcDown', mouth: 'smile'),
    MochiEmoji('sly', 'smileys', eyes: 'flat', mouth: 'smile'),
    MochiEmoji('peace', 'smileys', eyes: 'arcDown', mouth: 'flat'),
    // love
    MochiEmoji('hugheart', 'love', eyes: 'arcUp', mouth: 'smile', extras: ['heartHold']),
    MochiEmoji('hugheart2', 'love', body: 'violet', eyes: 'arcDown', mouth: 'smile', extras: ['heartHold']),
    MochiEmoji('hearteyes', 'love', body: 'pink', eyes: 'heart', mouth: 'bigOpen'),
    MochiEmoji('kiss', 'love', body: 'pink', eyes: 'arcDown', mouth: 'o', extras: ['heartOne']),
    MochiEmoji('lovepeach', 'love', body: 'peach', eyes: 'arcUp', mouth: 'smile', extras: ['hearts']),
    MochiEmoji('shyheart', 'love', eyes: 'dot', mouth: 'smile', extras: ['heartOne']),
    MochiEmoji('hearthappy', 'love', body: 'pink', eyes: 'dot', mouth: 'smile', extras: ['hearts']),
    MochiEmoji('inlove', 'love', eyes: 'dot', mouth: 'cat', extras: ['hearts']),
    MochiEmoji('sweetheart', 'love', body: 'peach', eyes: 'arcUp', mouth: 'cat', extras: ['heartHold']),
    MochiEmoji('blushheart', 'love', eyes: 'arcDown', mouth: 'cat', blush: 0.9, extras: ['heartOne']),
    // sad & cry
    MochiEmoji('sad', 'sad', eyes: 'big', mouth: 'frown', extras: ['tearDrop']),
    MochiEmoji('cry', 'sad', eyes: 'arcDown', mouth: 'frown', extras: ['streams']),
    MochiEmoji('sob', 'sad', eyes: 'squint', mouth: 'open', extras: ['streams']),
    MochiEmoji('down', 'sad', eyes: 'arcDown', mouth: 'frown'),
    MochiEmoji('puppy', 'sad', eyes: 'big', mouth: 'o', extras: ['tearDrop']),
    MochiEmoji('sweat', 'sad', eyes: 'flat', mouth: 'frown', extras: ['sweat']),
    MochiEmoji('broken', 'sad', body: 'pink', eyes: 'arcDown', mouth: 'frown', extras: ['brokenHeart']),
    MochiEmoji('rain', 'sad', eyes: 'arcDown', mouth: 'frown', extras: ['cloudRain']),
    // angry
    MochiEmoji('angry', 'angry', body: 'pink', eyes: 'angry', mouth: 'frown', extras: ['anger']),
    MochiEmoji('angryheart', 'angry', body: 'pink', eyes: 'angry', mouth: 'frown', extras: ['heartOne']),
    MochiEmoji('grumble', 'angry', eyes: 'angry', mouth: 'frown'),
    MochiEmoji('pout', 'angry', eyes: 'angry', mouth: 'flat'),
    MochiEmoji('fire', 'angry', body: 'pink', eyes: 'angry', mouth: 'frown', extras: ['flame']),
    MochiEmoji('sulk', 'angry', eyes: 'flat', mouth: 'frown'),
    MochiEmoji('tremble', 'angry', eyes: 'angry', mouth: 'frown', extras: ['shake']),
    MochiEmoji('furious', 'angry', body: 'pink', eyes: 'angry', mouth: 'bigOpen', extras: ['scribble']),
    // sleepy & tired
    MochiEmoji('zzz', 'sleepy', eyes: 'arcDown', mouth: 'flat', extras: ['zzz']),
    MochiEmoji('nightcap', 'sleepy', eyes: 'arcDown', mouth: 'smile', extras: ['nightcap']),
    MochiEmoji('snore', 'sleepy', eyes: 'arcDown', mouth: 'cat', extras: ['bubble']),
    MochiEmoji('tired', 'sleepy', eyes: 'flat', mouth: 'flat'),
    MochiEmoji('yawn', 'sleepy', eyes: 'arcDown', mouth: 'open', extras: ['bubble']),
    MochiEmoji('dreamy', 'sleepy', eyes: 'arcDown', mouth: 'smile', extras: ['sparkles']),
    // surprised
    MochiEmoji('shock', 'surprised', eyes: 'big', mouth: 'o', extras: ['exclaim']),
    MochiEmoji('starstruck', 'surprised', eyes: 'spark', mouth: 'smile', extras: ['sparkles']),
    MochiEmoji('wow', 'surprised', body: 'peach', eyes: 'squint', mouth: 'o', extras: ['shine']),
    MochiEmoji('confused', 'surprised', eyes: 'dot', mouth: 'flat', extras: ['question']),
    MochiEmoji('dizzy', 'surprised', eyes: 'swirl', mouth: 'o'),
    MochiEmoji('gasp', 'surprised', eyes: 'dot', mouth: 'tri', extras: ['exclaim']),
    // cool & fun
    MochiEmoji('shades', 'cool', eyes: 'shades', mouth: 'smile', extras: ['sparkles']),
    MochiEmoji('music', 'cool', body: 'violet', eyes: 'arcDown', mouth: 'smile', extras: ['headphones']),
    MochiEmoji('starcool', 'cool', eyes: 'arcUp', mouth: 'smile', extras: ['sparkles']),
    MochiEmoji('pixel', 'cool', eyes: 'pixel', mouth: 'smile', extras: ['sparkles']),
    MochiEmoji('grin', 'cool', body: 'lime', eyes: 'squint', mouth: 'smile', extras: ['sparkles']),
    MochiEmoji('thumbs', 'cool', eyes: 'arcUp', mouth: 'smile', extras: ['thumb']),
    // actions
    MochiEmoji('party', 'actions', body: 'rainbow', eyes: 'dot|arcUp', mouth: 'smile', extras: ['partyHat', 'confetti']),
    MochiEmoji('gift', 'actions', body: 'peach', eyes: 'arcUp', mouth: 'smile', extras: ['giftHold']),
    MochiEmoji('bigheart', 'actions', body: 'pink', eyes: 'arcUp', mouth: 'smile', extras: ['heartHold']),
    MochiEmoji('cheer', 'actions', body: 'lime', eyes: 'arcUp', mouth: 'bigOpen', extras: ['confetti']),
    MochiEmoji('proud', 'actions', body: 'rainbow', eyes: 'arcDown', mouth: 'smile', extras: ['sparkles']),
    MochiEmoji('thumbs2', 'actions', body: 'lime', eyes: 'dot', mouth: 'smile', extras: ['thumb']),
    // items & symbols (no mochi body)
    MochiEmoji('sym_heart', 'items', body: '', extras: ['sym_heart']),
    MochiEmoji('sym_star', 'items', body: '', extras: ['sym_star']),
    MochiEmoji('sym_sparkle', 'items', body: '', extras: ['sym_sparkle']),
    MochiEmoji('sym_exclaim', 'items', body: '', extras: ['sym_exclaim']),
    MochiEmoji('sym_question', 'items', body: '', extras: ['sym_question']),
    MochiEmoji('sym_heartline', 'items', body: '', extras: ['sym_heartline']),
    MochiEmoji('sym_crown', 'items', body: '', extras: ['sym_crown']),
    MochiEmoji('sym_flower', 'items', body: '', extras: ['sym_flower']),
    // stickers
    MochiEmoji('st_sleep', 'stickers', eyes: 'arcDown', mouth: 'flat', squash: 0.64, extras: ['zzz']),
    MochiEmoji('st_ufo', 'stickers', eyes: 'arcDown', mouth: 'smile', extras: ['ufo']),
    MochiEmoji('st_sprout', 'stickers', body: 'lime', eyes: 'arcDown', mouth: 'smile', extras: ['sprout']),
    MochiEmoji('st_king', 'stickers', body: 'peach', eyes: 'arcDown', mouth: 'smile', extras: ['crown']),
    MochiEmoji('st_party', 'stickers', body: 'rainbow', eyes: 'arcUp', mouth: 'bigOpen', extras: ['partyHat', 'confetti']),
    MochiEmoji('st_flame', 'stickers', body: 'pink', eyes: 'angry', mouth: 'frown', extras: ['flame']),
    MochiEmoji('st_dj', 'stickers', body: 'violet', eyes: 'arcUp', mouth: 'smile', extras: ['headphones', 'sparkles']),
    MochiEmoji('st_cloud', 'stickers', eyes: 'arcDown', mouth: 'frown', extras: ['cloudRain']),
  ];

  static final Map<String, int> _idx = {for (var i = 0; i < all.length; i++) all[i].id: i};

  static MochiEmoji byId(String id) => all[_idx[id] ?? 0];
  static List<MochiEmoji> inCat(String cat) => all.where((e) => e.cat == cat).toList();

  static String char(MochiEmoji e) => String.fromCharCode(base + _idx[e.id]!);

  static MochiEmoji? fromCode(int c) {
    final i = c - base;
    return (i >= 0 && i < all.length) ? all[i] : null;
  }

  /// Message made only of 1-3 mochi emoji (shown big, without a bubble).
  static bool isOnlyEmoji(String t) {
    var n = 0;
    for (final u in t.codeUnits) {
      if (u == 0x20 || u == 0x0A) continue;
      if (fromCode(u) == null) return false;
      n++;
    }
    return n > 0 && n <= 3;
  }

  /// For places that cannot draw (notifications, SMS previews).
  static String toPlain(String t) {
    final b = StringBuffer();
    for (final u in t.codeUnits) {
      b.write(fromCode(u) != null ? '\u{1F361}' : String.fromCharCode(u));
    }
    return b.toString();
  }

  /// Text with the private-use characters swapped for drawn mochi.
  static InlineSpan span(String text, TextStyle style, {double? size}) {
    final sz = size ?? (style.fontSize ?? 16) * 1.5;
    final out = <InlineSpan>[];
    var run = 0;
    for (var i = 0; i < text.length; i++) {
      final e = fromCode(text.codeUnitAt(i));
      if (e != null) {
        if (i > run) out.add(TextSpan(text: text.substring(run, i)));
        out.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: MochiEmojiView(e, size: sz),
        ));
        run = i + 1;
      }
    }
    if (run < text.length) out.add(TextSpan(text: text.substring(run)));
    return TextSpan(style: style, children: out);
  }
}

/// Drop-in replacement for Text that understands mochi emoji.
class MochiText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final double? emojiSize;
  final int? maxLines;
  final TextOverflow? overflow;
  const MochiText(this.text, {super.key, required this.style, this.emojiSize, this.maxLines, this.overflow});

  @override
  Widget build(BuildContext context) => Text.rich(
        MochiEmojis.span(text, style, size: emojiSize),
        maxLines: maxLines,
        overflow: overflow,
      );
}

/// TextField controller that shows mochi emoji inline while typing.
/// Each emoji is exactly one character, so the caret / selection / backspace
/// behave like normal text.  Keeps the IME underline (Burmese composing).
class MochiTextController extends TextEditingController {
  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final t = text;
    final sz = (style?.fontSize ?? 17) * 1.55;
    final comp = (withComposing && value.composing.isValid && !value.composing.isCollapsed) ? value.composing : null;
    final out = <InlineSpan>[];

    void flush(int from, int to) {
      if (to <= from) return;
      if (comp != null && comp.start < to && comp.end > from) {
        final a = math.max(from, comp.start), b = math.min(to, comp.end);
        if (a > from) out.add(TextSpan(text: t.substring(from, a)));
        out.add(TextSpan(text: t.substring(a, b), style: const TextStyle(decoration: TextDecoration.underline)));
        if (b < to) out.add(TextSpan(text: t.substring(b, to)));
      } else {
        out.add(TextSpan(text: t.substring(from, to)));
      }
    }

    var run = 0;
    for (var i = 0; i < t.length; i++) {
      final e = MochiEmojis.fromCode(t.codeUnitAt(i));
      if (e != null) {
        flush(run, i);
        out.add(WidgetSpan(alignment: PlaceholderAlignment.middle, child: MochiEmojiView(e, size: sz)));
        run = i + 1;
      }
    }
    flush(run, t.length);
    return TextSpan(style: style, children: out);
  }
}

class MochiEmojiView extends StatelessWidget {
  final MochiEmoji e;
  final double? size; // null = fill the parent
  const MochiEmojiView(this.e, {super.key, this.size});

  @override
  Widget build(BuildContext context) {
    final paint = RepaintBoundary(child: CustomPaint(painter: _MochiPainter(e)));
    if (size == null) return SizedBox.expand(child: paint);
    return SizedBox(width: size, height: size, child: paint);
  }
}

// ======================================================================
//                               PAINTER
// ======================================================================
class _MochiPainter extends CustomPainter {
  final MochiEmoji e;
  const _MochiPainter(this.e);

  static const ink = Color(0xFF2B2A7E);
  static const _white = Colors.white;

  // [left/bottom tint, right/bottom tint, accent]
  static const _pal = <String, List<Color>>{
    'blue': [Color(0xFF7CC4FF), Color(0xFFB7A0FF), Color(0xFFFFB8E8)],
    'violet': [Color(0xFFA48BFF), Color(0xFF8CC6FF), Color(0xFFFFB9EA)],
    'pink': [Color(0xFFFF7CAE), Color(0xFFFFA27A), Color(0xFFFFD27A)],
    'peach': [Color(0xFFFFC38F), Color(0xFFFFA8C5), Color(0xFFFFE29A)],
    'lime': [Color(0xFF9EEA8A), Color(0xFFFFF18F), Color(0xFF8FE3D6)],
    'rainbow': [Color(0xFF74C0FF), Color(0xFFFF9BD6), Color(0xFFFFE27A)],
  };

  @override
  bool shouldRepaint(covariant _MochiPainter old) => old.e != e;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 100;
    canvas.save();
    canvas.scale(s);
    if (e.isSymbol) {
      _symbol(canvas, e.extras.first);
    } else {
      _mochi(canvas);
    }
    canvas.restore();
  }

  // ------------------------------------------------------------- helpers
  Path _bodyPath() => Path()
    ..moveTo(8, 76)
    ..cubicTo(4, 52, 24, 22, 50, 22)
    ..cubicTo(76, 22, 96, 52, 92, 76)
    ..cubicTo(91, 84, 80, 86, 50, 86)
    ..cubicTo(20, 86, 9, 84, 8, 76)
    ..close();

  Path _heartPath(double cx, double cy, double w) {
    final h = w * 0.92;
    return Path()
      ..moveTo(cx, cy + 0.36 * h)
      ..cubicTo(cx - 0.56 * w, cy + 0.0 * h, cx - 0.5 * w, cy - 0.4 * h, cx - 0.25 * w, cy - 0.4 * h)
      ..cubicTo(cx - 0.1 * w, cy - 0.4 * h, cx, cy - 0.3 * h, cx, cy - 0.2 * h)
      ..cubicTo(cx, cy - 0.3 * h, cx + 0.1 * w, cy - 0.4 * h, cx + 0.25 * w, cy - 0.4 * h)
      ..cubicTo(cx + 0.5 * w, cy - 0.4 * h, cx + 0.56 * w, cy + 0.0 * h, cx, cy + 0.36 * h)
      ..close();
  }

  void _heart(Canvas c, double cx, double cy, double w, {Color a = const Color(0xFFFF8CB8), Color b = const Color(0xFFFF4D8D)}) {
    final p = _heartPath(cx, cy, w);
    c.drawPath(
        p,
        Paint()
          ..shader = LinearGradient(colors: [a, b], begin: Alignment.topLeft, end: Alignment.bottomRight)
              .createShader(Rect.fromCenter(center: Offset(cx, cy), width: w, height: w)));
    c.drawOval(Rect.fromCenter(center: Offset(cx - w * 0.24, cy - w * 0.2), width: w * 0.2, height: w * 0.12),
        Paint()..color = _white.withOpacity(0.7));
  }

  Path _star4(double cx, double cy, double r) {
    final k = r * 0.16;
    return Path()
      ..moveTo(cx, cy - r)
      ..quadraticBezierTo(cx + k, cy - k, cx + r, cy)
      ..quadraticBezierTo(cx + k, cy + k, cx, cy + r)
      ..quadraticBezierTo(cx - k, cy + k, cx - r, cy)
      ..quadraticBezierTo(cx - k, cy - k, cx, cy - r)
      ..close();
  }

  void _sparkle(Canvas c, double cx, double cy, double r) {
    c.drawPath(_star4(cx, cy, r), Paint()..color = const Color(0xFFFFD84A));
    c.drawPath(_star4(cx, cy, r * 0.5), Paint()..color = const Color(0xFFFFF3B0));
  }

  void _drop(Canvas c, double x, double y, double s, {Color color = const Color(0xFF6FC3FF)}) {
    final p = Path()
      ..moveTo(x, y - s)
      ..cubicTo(x + s * 0.9, y - s * 0.1, x + s * 0.7, y + s * 0.8, x, y + s * 0.8)
      ..cubicTo(x - s * 0.7, y + s * 0.8, x - s * 0.9, y - s * 0.1, x, y - s)
      ..close();
    c.drawPath(p, Paint()..color = color);
    c.drawCircle(Offset(x - s * 0.25, y + s * 0.1), s * 0.17, Paint()..color = _white.withOpacity(0.8));
  }

  void _text(Canvas c, String t, Offset center, double size, Color col, {double rot = 0}) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(fontSize: size, fontWeight: FontWeight.w900, color: col)),
      textDirection: TextDirection.ltr,
    )..layout();
    c.save();
    c.translate(center.dx, center.dy);
    c.rotate(rot);
    tp.paint(c, Offset(-tp.width / 2, -tp.height / 2));
    c.restore();
  }

  Paint get _line => Paint()
    ..color = ink
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.7
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  // ---------------------------------------------------------------- mochi
  void _mochi(Canvas c) {
    final pal = _pal[e.body] ?? _pal['blue']!;

    // ground shadow
    c.drawOval(const Rect.fromLTWH(16, 82, 68, 9),
        Paint()..color = const Color(0x33503CB4)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));

    c.save();
    if (e.squash != 1) {
      c.translate(0, 86);
      c.scale(1, e.squash);
      c.translate(0, -86);
    }

    final body = _bodyPath();
    c.save();
    c.clipPath(body);
    final pale = Color.lerp(pal[0], _white, 0.8)!;
    c.drawRect(
        const Rect.fromLTWH(0, 0, 100, 100),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_white.withOpacity(0.96), pale],
          ).createShader(const Rect.fromLTWH(0, 20, 100, 70)));
    void blob(Offset o, double r, Color col, double a) {
      c.drawCircle(
          o,
          r,
          Paint()
            ..shader = RadialGradient(colors: [col.withOpacity(a), col.withOpacity(0)])
                .createShader(Rect.fromCircle(center: o, radius: r)));
    }

    blob(const Offset(22, 76), 36, pal[0], 0.9);
    blob(const Offset(80, 76), 34, pal[1], 0.85);
    blob(const Offset(52, 88), 28, pal[2], 0.8);
    blob(const Offset(50, 40), 30, pal[0], 0.22);
    c.drawOval(Rect.fromCenter(center: const Offset(33, 38), width: 24, height: 10),
        Paint()..color = _white.withOpacity(0.6)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2));
    c.restore();
    c.drawPath(
        body,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = _white.withOpacity(0.85));

    // tuft
    if (!e.extras.contains('sprout')) {
      final tuft = Path()
        ..moveTo(44, 25)
        ..cubicTo(43, 16, 50, 10, 57, 14)
        ..cubicTo(60, 18, 57, 22, 56, 26)
        ..close();
      c.drawPath(
          tuft,
          Paint()
            ..shader = LinearGradient(colors: [_white, pale], begin: Alignment.topCenter, end: Alignment.bottomCenter)
                .createShader(const Rect.fromLTWH(43, 10, 16, 16)));
      c.drawPath(
          tuft,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = _white.withOpacity(0.85));
    }

    // blush
    for (final x in [26.0, 74.0]) {
      final o = Offset(x, 66);
      c.drawOval(
          Rect.fromCenter(center: o, width: 15, height: 9),
          Paint()
            ..shader = RadialGradient(colors: [const Color(0xFFFF7CAE).withOpacity(e.blush), const Color(0xFFFF7CAE).withOpacity(0)])
                .createShader(Rect.fromCenter(center: o, width: 15, height: 9)));
    }

    _eyes(c);
    _mouth(c);
    c.restore();

    for (final x in e.extras) {
      _extra(c, x, pal);
    }
  }

  void _eyes(Canvas c) {
    final parts = e.eyes.split('|');
    final l = parts[0], r = parts.length > 1 ? parts[1] : parts[0];
    if (l == 'shades') {
      final f = Paint()..color = const Color(0xFF14123A);
      c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(21, 50, 26, 14), const Radius.circular(5)), f);
      c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(53, 50, 26, 14), const Radius.circular(5)), f);
      c.drawRect(const Rect.fromLTWH(46, 52, 8, 2.6), f);
      c.drawLine(const Offset(21, 53), const Offset(16, 51), Paint()..color = const Color(0xFF14123A)..strokeWidth = 2.4..strokeCap = StrokeCap.round);
      c.drawLine(const Offset(79, 53), const Offset(84, 51), Paint()..color = const Color(0xFF14123A)..strokeWidth = 2.4..strokeCap = StrokeCap.round);
      final h = Paint()..color = _white.withOpacity(0.45)..strokeWidth = 1.8..strokeCap = StrokeCap.round;
      c.drawLine(const Offset(26, 54), const Offset(31, 54), h);
      c.drawLine(const Offset(58, 54), const Offset(63, 54), h);
      return;
    }
    if (l == 'pixel') {
      final f = Paint()..color = const Color(0xFF14123A);
      c.drawRect(const Rect.fromLTWH(20, 50, 60, 6), f);
      c.drawRect(const Rect.fromLTWH(24, 56, 20, 6), f);
      c.drawRect(const Rect.fromLTWH(56, 56, 20, 6), f);
      c.drawRect(const Rect.fromLTWH(28, 62, 12, 3), f);
      c.drawRect(const Rect.fromLTWH(60, 62, 12, 3), f);
      c.drawRect(const Rect.fromLTWH(27, 57, 5, 2), Paint()..color = _white.withOpacity(0.5));
      c.drawRect(const Rect.fromLTWH(59, 57, 5, 2), Paint()..color = _white.withOpacity(0.5));
      return;
    }
    _eye(c, l, 36, 58, -1);
    _eye(c, r, 64, 58, 1);
  }

  void _eye(Canvas c, String st, double x, double y, int side) {
    final fill = Paint()..color = ink;
    switch (st) {
      case 'dot':
        c.drawCircle(Offset(x, y), 3.7, fill);
        c.drawCircle(Offset(x - 1.1, y - 1.3), 1.1, Paint()..color = _white);
        break;
      case 'big':
        c.drawCircle(Offset(x, y), 5.3, fill);
        c.drawCircle(Offset(x - 1.6, y - 1.8), 1.7, Paint()..color = _white);
        c.drawCircle(Offset(x + 1.6, y + 1.8), 0.9, Paint()..color = _white.withOpacity(0.8));
        break;
      case 'arcUp':
        c.drawPath(Path()..moveTo(x - 6, y + 2.5)..quadraticBezierTo(x, y - 6, x + 6, y + 2.5), _line);
        break;
      case 'arcDown':
        c.drawPath(Path()..moveTo(x - 6, y - 1)..quadraticBezierTo(x, y + 5, x + 6, y - 1), _line);
        break;
      case 'squint':
        final p = Path();
        if (side < 0) {
          p..moveTo(x - 5, y - 4.5)..lineTo(x + 3, y)..lineTo(x - 5, y + 4.5);
        } else {
          p..moveTo(x + 5, y - 4.5)..lineTo(x - 3, y)..lineTo(x + 5, y + 4.5);
        }
        c.drawPath(p, _line);
        break;
      case 'flat':
        c.drawLine(Offset(x - 5.5, y), Offset(x + 5.5, y), _line);
        break;
      case 'angry':
        c.drawCircle(Offset(x, y + 1), 3.3, fill);
        c.drawCircle(Offset(x - 1, y), 1, Paint()..color = _white);
        final b = _line..strokeWidth = 2.4;
        if (side < 0) {
          c.drawLine(Offset(x - 7, y - 8), Offset(x + 3.5, y - 4.2), b);
        } else {
          c.drawLine(Offset(x + 7, y - 8), Offset(x - 3.5, y - 4.2), b);
        }
        break;
      case 'spark':
        c.drawCircle(Offset(x, y), 5.6, fill);
        c.drawPath(_star4(x, y, 3.4), Paint()..color = _white);
        break;
      case 'heart':
        c.drawPath(_heartPath(x, y, 14), Paint()..color = const Color(0xFFFF3D7F));
        c.drawCircle(Offset(x - 2.4, y - 2.2), 1.1, Paint()..color = _white.withOpacity(0.8));
        break;
      case 'swirl':
        final sp = Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.7;
        c.drawCircle(Offset(x, y), 5.4, sp);
        c.drawCircle(Offset(x, y), 2.4, sp);
        break;
      default:
        c.drawCircle(Offset(x, y), 3.6, fill);
    }
  }

  void _mouth(Canvas c) {
    final fill = Paint()..color = ink;
    final pink = Paint()..color = const Color(0xFFFF7DA8);
    switch (e.mouth) {
      case 'smile':
        c.drawPath(Path()..moveTo(44, 66.5)..quadraticBezierTo(50, 73, 56, 66.5), _line);
        break;
      case 'cat':
        c.drawPath(
            Path()
              ..moveTo(43.5, 66)
              ..quadraticBezierTo(46.7, 71.5, 50, 66.2)
              ..quadraticBezierTo(53.3, 71.5, 56.5, 66),
            _line);
        break;
      case 'open':
        c.drawOval(Rect.fromCenter(center: const Offset(50, 69.5), width: 9, height: 11), fill);
        c.drawOval(Rect.fromCenter(center: const Offset(50, 72.6), width: 5.4, height: 3.4), pink);
        break;
      case 'bigOpen':
        c.save();
        final m = Path()
          ..moveTo(41, 64)
          ..quadraticBezierTo(50, 66, 59, 64)
          ..quadraticBezierTo(58, 77, 50, 77)
          ..quadraticBezierTo(42, 77, 41, 64)
          ..close();
        c.clipPath(m);
        c.drawPath(m, fill);
        c.drawOval(Rect.fromCenter(center: const Offset(50, 75.5), width: 9, height: 6), pink);
        c.restore();
        break;
      case 'frown':
        c.drawPath(Path()..moveTo(44, 71)..quadraticBezierTo(50, 65, 56, 71), _line);
        break;
      case 'flat':
        c.drawLine(const Offset(45.5, 69), const Offset(54.5, 69), _line);
        break;
      case 'tri':
        c.drawPath(
            Path()
              ..moveTo(46.5, 70)
              ..lineTo(53.5, 70)
              ..lineTo(50, 64.5)
              ..close(),
            _line..strokeWidth = 2.2);
        break;
      case 'o':
        c.drawCircle(const Offset(50, 69), 3, _line..strokeWidth = 2.4);
        break;
      case 'tongue':
        c.drawPath(
            Path()
              ..moveTo(47, 68.8)
              ..quadraticBezierTo(50, 69.6, 53, 68.8)
              ..lineTo(53, 73)
              ..quadraticBezierTo(50, 77, 47, 73)
              ..close(),
            pink);
        c.drawPath(Path()..moveTo(44, 66.5)..quadraticBezierTo(50, 72, 56, 66.5), _line);
        break;
      default:
        break;
    }
  }

  // --------------------------------------------------------------- extras
  void _extra(Canvas c, String name, List<Color> pal) {
    switch (name) {
      case 'hearts':
        _heart(c, 77, 28, 11);
        _heart(c, 89, 41, 8, a: const Color(0xFFFFA8C8), b: const Color(0xFFFF6FA3));
        _heart(c, 68, 15, 7, a: const Color(0xFFFFA8C8), b: const Color(0xFFFF6FA3));
        break;
      case 'heartOne':
        _heart(c, 78, 28, 14);
        break;
      case 'heartHold':
        for (final x in [33.0, 67.0]) {
          c.drawOval(Rect.fromCenter(center: Offset(x, 74), width: 14, height: 10),
              Paint()..color = Color.lerp(pal[0], _white, 0.5)!);
          c.drawOval(
              Rect.fromCenter(center: Offset(x, 74), width: 14, height: 10),
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.1
                ..color = _white.withOpacity(0.9));
        }
        _heart(c, 50, 79, 28);
        break;
      case 'brokenHeart':
        _heart(c, 78, 28, 16);
        c.drawPath(
            Path()
              ..moveTo(78, 18)
              ..lineTo(75, 25)
              ..lineTo(80, 28)
              ..lineTo(76, 36),
            Paint()
              ..color = _white
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.8
              ..strokeJoin = StrokeJoin.round);
        break;
      case 'sparkles':
        _sparkle(c, 78, 26, 8);
        _sparkle(c, 89, 41, 5);
        _sparkle(c, 66, 14, 4);
        break;
      case 'shine':
        final p = Paint()
          ..color = const Color(0xFFFFC93C)
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round;
        for (final a in [-1.75, -1.05, -0.35]) {
          c.drawLine(Offset(74 + 7 * math.cos(a), 30 + 7 * math.sin(a)),
              Offset(74 + 13 * math.cos(a), 30 + 13 * math.sin(a)), p);
        }
        break;
      case 'zzz':
        _text(c, 'Z', const Offset(74, 18), 15, const Color(0xFF7B4DFF));
        _text(c, 'z', const Offset(88, 7), 10, const Color(0xFF9A7BFF));
        break;
      case 'anger':
        final p = Paint()
          ..color = const Color(0xFFFF4D4D)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round;
        const cx = 78.0, cy = 26.0;
        c.drawArc(Rect.fromCircle(center: const Offset(cx - 5, cy - 5), radius: 4.5), 0, math.pi / 2, false, p);
        c.drawArc(Rect.fromCircle(center: const Offset(cx + 5, cy - 5), radius: 4.5), math.pi / 2, math.pi / 2, false, p);
        c.drawArc(Rect.fromCircle(center: const Offset(cx + 5, cy + 5), radius: 4.5), math.pi, math.pi / 2, false, p);
        c.drawArc(Rect.fromCircle(center: const Offset(cx - 5, cy + 5), radius: 4.5), math.pi * 1.5, math.pi / 2, false, p);
        break;
      case 'sweat':
        _drop(c, 78, 34, 7);
        break;
      case 'tearDrop':
        _drop(c, 30, 69, 4.5);
        break;
      case 'tearJoy':
        _drop(c, 21, 52, 4.5);
        _drop(c, 79, 52, 4.5);
        break;
      case 'streams':
        for (final x in [29.0, 62.0]) {
          final r = RRect.fromRectAndCorners(Rect.fromLTWH(x, 62, 9, 24),
              bottomLeft: const Radius.circular(3), bottomRight: const Radius.circular(3), topLeft: const Radius.circular(4), topRight: const Radius.circular(4));
          c.drawRRect(
              r,
              Paint()
                ..shader = const LinearGradient(
                        colors: [Color(0xFF4FB4FF), Color(0xCC8FD3FF)], begin: Alignment.topCenter, end: Alignment.bottomCenter)
                    .createShader(Rect.fromLTWH(x, 62, 9, 24)));
          c.drawRect(Rect.fromLTWH(x + 2, 64, 1.6, 16), Paint()..color = _white.withOpacity(0.45));
        }
        break;
      case 'flame':
        final f = Path()
          ..moveTo(32, 28)
          ..cubicTo(24, 16, 38, 14, 38, 3)
          ..cubicTo(46, 9, 47, 13, 50, 5)
          ..cubicTo(54, 13, 60, 11, 60, 2)
          ..cubicTo(68, 12, 78, 19, 68, 28)
          ..close();
        c.drawPath(
            f,
            Paint()
              ..shader = const LinearGradient(
                      colors: [Color(0xFFFF4B2B), Color(0xFFFFA52E), Color(0xFFFFE066)], begin: Alignment.topCenter, end: Alignment.bottomCenter)
                  .createShader(const Rect.fromLTWH(24, 0, 54, 30)));
        break;
      case 'crown':
        final p = Path()
          ..moveTo(36, 25)
          ..lineTo(38, 10)
          ..lineTo(45, 18)
          ..lineTo(50, 7)
          ..lineTo(55, 18)
          ..lineTo(62, 10)
          ..lineTo(64, 25)
          ..close();
        c.drawPath(p, Paint()..color = const Color(0xFFFFD23F));
        c.drawPath(
            p,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.3
              ..strokeJoin = StrokeJoin.round
              ..color = const Color(0xFFFFA800));
        for (final o in const [Offset(38, 10), Offset(50, 7), Offset(62, 10)]) {
          c.drawCircle(o, 2, Paint()..color = const Color(0xFFFFF3B0));
        }
        break;
      case 'partyHat':
        final h = Path()
          ..moveTo(38, 27)
          ..lineTo(58, 2)
          ..lineTo(68, 24)
          ..close();
        c.drawPath(
            h,
            Paint()
              ..shader = const LinearGradient(colors: [Color(0xFFFF7CC8), Color(0xFFFFC857)], begin: Alignment.topLeft, end: Alignment.bottomRight)
                  .createShader(const Rect.fromLTWH(38, 2, 30, 25)));
        c.drawLine(const Offset(46, 17), const Offset(62, 17), Paint()..color = _white.withOpacity(0.7)..strokeWidth = 2);
        c.drawCircle(const Offset(58, 3), 3.4, Paint()..color = const Color(0xFFFFE066));
        break;
      case 'confetti':
        final cols = [const Color(0xFFFF7CC8), const Color(0xFF6FD6FF), const Color(0xFFFFD84A), const Color(0xFFA48BFF)];
        const pos = [Offset(16, 18), Offset(84, 12), Offset(10, 40), Offset(92, 34), Offset(26, 8)];
        for (var i = 0; i < pos.length; i++) {
          c.save();
          c.translate(pos[i].dx, pos[i].dy);
          c.rotate(i * 0.9);
          c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-3, -1.5, 6, 3), const Radius.circular(1)), Paint()..color = cols[i % cols.length]);
          c.restore();
        }
        break;
      case 'nightcap':
        final cap = Path()
          ..moveTo(28, 28)
          ..quadraticBezierTo(34, 4, 64, 10)
          ..quadraticBezierTo(76, 16, 72, 28)
          ..close();
        c.drawPath(cap, Paint()..color = const Color(0xFF6C8CF0));
        c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(26, 23, 48, 8), const Radius.circular(4)), Paint()..color = _white.withOpacity(0.95));
        c.drawCircle(const Offset(74, 11), 4.4, Paint()..color = _white);
        break;
      case 'sprout':
        final g = Paint()
          ..shader = const LinearGradient(colors: [Color(0xFF5BD66A), Color(0xFFB4EA6E)], begin: Alignment.bottomCenter, end: Alignment.topCenter)
              .createShader(const Rect.fromLTWH(34, 4, 32, 22));
        c.drawPath(
            Path()
              ..moveTo(50, 25)
              ..cubicTo(40, 24, 33, 16, 37, 8)
              ..cubicTo(46, 8, 51, 16, 50, 25)
              ..close(),
            g);
        c.drawPath(
            Path()
              ..moveTo(50, 25)
              ..cubicTo(60, 24, 67, 16, 63, 8)
              ..cubicTo(54, 8, 49, 16, 50, 25)
              ..close(),
            g);
        break;
      case 'question':
        _text(c, '?', const Offset(78, 22), 26, const Color(0xFF8B5CF6), rot: 0.2);
        break;
      case 'exclaim':
        _text(c, '!!', const Offset(76, 18), 24, const Color(0xFF7B4DFF), rot: 0.15);
        break;
      case 'cloudRain':
        final cl = Paint()..color = const Color(0xFF6E73A8);
        c.drawCircle(const Offset(40, 15), 8, cl);
        c.drawCircle(const Offset(52, 11), 10, cl);
        c.drawCircle(const Offset(62, 16), 8, cl);
        c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(34, 15, 34, 9), const Radius.circular(4.5)), cl);
        final rn = Paint()
          ..color = const Color(0xFF6FC3FF)
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round;
        for (final x in [42.0, 51.0, 60.0]) {
          c.drawLine(Offset(x, 27), Offset(x - 1.5, 33), rn);
        }
        break;
      case 'headphones':
        final band = Paint()
          ..color = const Color(0xFF6E4CF0)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round;
        c.drawPath(Path()..moveTo(15, 54)..cubicTo(10, 14, 90, 14, 85, 54), band);
        for (final x in [7.0, 82.0]) {
          c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, 46, 11, 22), const Radius.circular(5)), Paint()..color = const Color(0xFF6E4CF0));
          c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x + 2.4, 49, 3, 14), const Radius.circular(2)), Paint()..color = _white.withOpacity(0.4));
        }
        break;
      case 'bubble':
        c.drawCircle(const Offset(68, 62), 7, Paint()..color = _white.withOpacity(0.55));
        c.drawCircle(
            const Offset(68, 62),
            7,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.4
              ..color = const Color(0xFF8FD3FF));
        c.drawCircle(const Offset(66, 60), 1.6, Paint()..color = _white);
        break;
      case 'thumb':
        final hand = Paint()..color = const Color(0xFFFDF8FF);
        final edge = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..color = const Color(0xFFB9A2FF);
        final th = RRect.fromRectAndRadius(const Rect.fromLTWH(72, 52, 9, 20), const Radius.circular(4.5));
        final fist = RRect.fromRectAndRadius(const Rect.fromLTWH(62, 66, 27, 22), const Radius.circular(8));
        c.drawRRect(th, hand);
        c.drawRRect(th, edge);
        c.drawRRect(fist, hand);
        c.drawRRect(fist, edge);
        for (final y in [72.0, 78.0, 84.0]) {
          c.drawLine(Offset(70, y), Offset(78, y), Paint()..color = const Color(0xFFD9CCFF)..strokeWidth = 1.2);
        }
        break;
      case 'giftHold':
        final box = Paint()..color = const Color(0xFFFF6FA5);
        c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(35, 75, 30, 17), const Radius.circular(3)), box);
        c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(32, 70, 36, 8), const Radius.circular(3)), Paint()..color = const Color(0xFFFF4F92));
        c.drawRect(const Rect.fromLTWH(47, 70, 6, 22), Paint()..color = const Color(0xFFFFD84A));
        c.drawCircle(const Offset(44, 67), 3.8, Paint()..color = const Color(0xFFFFD84A));
        c.drawCircle(const Offset(56, 67), 3.8, Paint()..color = const Color(0xFFFFD84A));
        break;
      case 'ufo':
        c.drawOval(
            const Rect.fromLTWH(8, 78, 84, 15),
            Paint()
              ..shader = const LinearGradient(colors: [Color(0xFFB8C0FF), Color(0xFF8A94E8)], begin: Alignment.topCenter, end: Alignment.bottomCenter)
                  .createShader(const Rect.fromLTWH(8, 78, 84, 15)));
        for (final x in [24.0, 38.0, 50.0, 62.0, 76.0]) {
          c.drawCircle(Offset(x, 86), 1.8, Paint()..color = const Color(0xFFFFE066));
        }
        break;
      case 'shake':
        final p = Paint()
          ..color = const Color(0xFF7B4DFF).withOpacity(0.7)
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round;
        for (final x in [3.0, 7.0, 93.0, 97.0]) {
          c.drawLine(Offset(x, 44), Offset(x, 60), p);
        }
        break;
      case 'scribble':
        final sp = Path()..moveTo(60, 14);
        for (var t = 0.0; t < 6.2 * 2; t += 0.3) {
          final r = 1 + t * 0.55;
          sp.lineTo(60 + r * math.cos(t), 14 + r * math.sin(t));
        }
        c.drawPath(
            sp,
            Paint()
              ..color = const Color(0xFF3A2A6E)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.6
              ..strokeCap = StrokeCap.round);
        break;
      default:
        break;
    }
  }

  // -------------------------------------------------------------- symbols
  void _symbol(Canvas c, String name) {
    switch (name) {
      case 'sym_heart':
        c.drawOval(const Rect.fromLTWH(22, 82, 56, 8), Paint()..color = const Color(0x33503CB4)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
        _heart(c, 50, 50, 74);
        break;
      case 'sym_star':
        final p = Path();
        for (var i = 0; i < 10; i++) {
          final a = -math.pi / 2 + i * math.pi / 5;
          final r = i.isEven ? 36.0 : 17.0;
          final pt = Offset(50 + r * math.cos(a), 52 + r * math.sin(a));
          i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
        }
        p.close();
        final g = const LinearGradient(colors: [Color(0xFFA99BFF), Color(0xFF6F7BF0)], begin: Alignment.topLeft, end: Alignment.bottomRight)
            .createShader(const Rect.fromLTWH(14, 14, 72, 72));
        c.drawPath(p, Paint()..shader = g);
        c.drawPath(
            p,
            Paint()
              ..shader = g
              ..style = PaintingStyle.stroke
              ..strokeWidth = 7
              ..strokeJoin = StrokeJoin.round);
        break;
      case 'sym_sparkle':
        _sparkle(c, 46, 56, 34);
        _sparkle(c, 78, 24, 13);
        _sparkle(c, 24, 22, 8);
        break;
      case 'sym_exclaim':
        _text(c, '!!', const Offset(50, 52), 78, const Color(0xFF7B4DFF));
        break;
      case 'sym_question':
        _text(c, '?', const Offset(50, 52), 88, const Color(0xFF8B5CF6));
        break;
      case 'sym_heartline':
        c.drawPath(
            _heartPath(50, 50, 70),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 6
              ..strokeJoin = StrokeJoin.round
              ..color = const Color(0xFF6E4CF0));
        break;
      case 'sym_crown':
        c.save();
        c.translate(50, 50);
        c.scale(2.3);
        c.translate(-50, -16);
        _extra(c, 'crown', _pal['blue']!);
        c.restore();
        break;
      case 'sym_flower':
        final pet = Paint()..color = const Color(0xFFFF8FD0);
        for (var i = 0; i < 5; i++) {
          final a = -math.pi / 2 + i * 2 * math.pi / 5;
          c.drawCircle(Offset(50 + 19 * math.cos(a), 50 + 19 * math.sin(a)), 15, pet);
        }
        c.drawCircle(const Offset(50, 50), 12, Paint()..color = const Color(0xFFFFE066));
        c.drawCircle(const Offset(46, 46), 3, Paint()..color = _white.withOpacity(0.7));
        break;
      default:
        break;
    }
  }
}

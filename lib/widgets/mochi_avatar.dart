import 'package:flutter/material.dart';
import '../theme.dart';

class MochiAvatar extends StatelessWidget {
  final String kind; // blue|peach|teal|pink|lime
  final double size;
  final bool online;
  final bool ring;
  const MochiAvatar({super.key, required this.kind, this.size = 56, this.online = false, this.ring = true});

  static const kinds = ['blue', 'peach', 'teal', 'pink', 'lime'];

  @override
  Widget build(BuildContext context) {
    final k = kinds.contains(kind) ? kind : 'blue';
    return SizedBox(
      width: size,
      height: size,
      child: Stack(clipBehavior: Clip.none, children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            border: ring ? Border.all(color: Colors.white.withOpacity(0.85), width: size * 0.04) : null,
            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 10, offset: Offset(0, 4))],
          ),
          child: ClipOval(child: Image.asset('assets/mochi/av_$k.png', fit: BoxFit.cover, cacheWidth: (size * 3).round())),
        ),
        if (online)
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              width: size * 0.28,
              height: size * 0.28,
              decoration: BoxDecoration(
                color: C.online,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: size * 0.04),
              ),
            ),
          ),
      ]),
    );
  }
}

import 'package:flutter/material.dart';
import '../config.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import 'setup_screen.dart';

/// Mock-up image 1.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MochiBg(
      asset: Bg.hearts,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: 6),
              SizedBox(
                height: 48,
                child: Stack(alignment: Alignment.center, children: [
                  const Align(alignment: Alignment.centerLeft, child: Icon(Icons.chevron_left_rounded, color: Colors.white, size: 36)),
                  Text(Strings.welcomeTitle, style: ts(19, FontWeight.w800, Colors.white)),
                  const Align(alignment: Alignment.centerRight, child: Icon(Icons.music_note_rounded, color: Colors.white, size: 30)),
                ]),
              ),
              const Spacer(flex: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(18)),
                child: Text(Strings.welcomeBadge, style: ts(20, FontWeight.w800, Colors.white)),
              ),
              const SizedBox(height: 12),
              Text(Strings.welcomeHead1, style: ts(54, FontWeight.w900, Colors.black, h: 1.0)),
              Stack(clipBehavior: Clip.none, children: [
                Text(Strings.welcomeHead2, style: ts(58, FontWeight.w900, Colors.black, h: 1.0)),
                Positioned(left: 70, right: -4, bottom: -10, height: 26, child: CustomPaint(painter: _SquigglePainter())),
              ]),
              const SizedBox(height: 26),
              Text(Strings.welcomeBody, style: ts(15.5, FontWeight.w700, C.ink, h: 1.4)),
              const SizedBox(height: 26),
              Row(children: [
                Expanded(child: _pill(Strings.pill1)),
                const SizedBox(width: 10),
                Expanded(child: _pill(Strings.pill2)),
              ]),
              const SizedBox(height: 10),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 0), child: _pill(Strings.pill3)),
              const Spacer(flex: 6),
              GestureDetector(
                onTap: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const SetupScreen())),
                child: Container(
                  height: 64,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(40)),
                  child: Stack(alignment: Alignment.center, children: [
                    Text(Strings.startBtn, style: ts(21, FontWeight.w800, Colors.white)),
                    const Align(alignment: Alignment.centerRight, child: Padding(padding: EdgeInsets.only(right: 26), child: Icon(Icons.chevron_right_rounded, color: Colors.white, size: 26))),
                  ]),
                ),
              ),
              const SizedBox(height: 14),
              Center(
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.diamond_outlined, size: 18, color: C.violet),
                  const SizedBox(width: 6),
                  Text(Strings.welcomeFoot, style: ts(13.5, FontWeight.w700, C.violet)),
                ]),
              ),
              const SizedBox(height: 12),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _pill(String t) => Glass(
        radius: 32,
        fill: const Color(0x59FFFFFF),
        padding: const EdgeInsets.symmetric(vertical: 15),
        child: Center(child: Text(t, style: ts(16.5, FontWeight.w800, C.violetDeep))),
      );
}

/// Hand-drawn pink underline with a loop and a tiny heart.
class _SquigglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = const Color(0xFFFF4FA8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    final w = s.width, h = s.height;
    final path = Path()
      ..moveTo(0, h * 0.55)
      ..cubicTo(w * 0.25, h * 0.95, w * 0.55, h * 0.95, w * 0.78, h * 0.62)
      ..cubicTo(w * 0.9, h * 0.4, w * 0.98, h * 0.9, w * 0.88, h * 0.95)
      ..cubicTo(w * 0.8, h, w * 0.8, h * 0.45, w * 0.95, h * 0.35);
    canvas.drawPath(path, p);
    final heart = Path()
      ..moveTo(w * 0.97, h * 0.2)
      ..cubicTo(w * 0.93, h * -0.1, w * 0.99, h * -0.2, w, h * 0.0)
      ..cubicTo(w * 1.01, h * -0.2, w * 1.07, h * -0.1, w * 0.97, h * 0.2);
    canvas.drawPath(heart, Paint()..color = const Color(0xFFFF4FA8));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

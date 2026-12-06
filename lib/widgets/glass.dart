import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme.dart';

/// Full-screen wallpaper + transparent scaffold content.
class MochiBg extends StatelessWidget {
  final String asset;
  final Widget child;
  final Alignment alignment;
  const MochiBg({super.key, required this.asset, required this.child, this.alignment = Alignment.topCenter});

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Stack(fit: StackFit.expand, children: [
        Image.asset(asset, fit: BoxFit.cover, alignment: alignment, gaplessPlayback: true),
        child,
      ]),
    );
  }
}

class Bg {
  static const hearts = 'assets/bg/bg_hearts.png';
  static const cloud = 'assets/bg/bg_mochi_cloud.png';
  static const bokeh = 'assets/bg/bg_bokeh.png';
}

/// Frosted glass surface used everywhere (bubbles, pills, nav bar, keys).
class Glass extends StatelessWidget {
  final Widget? child;
  final double radius;
  final Color? fill;
  final Gradient? gradient;
  final EdgeInsetsGeometry? padding;
  final double blur;
  final double? width;
  final double? height;
  final double borderWidth;
  final Color? borderColor;

  const Glass({
    super.key,
    this.child,
    this.radius = 24,
    this.fill,
    this.gradient,
    this.padding,
    this.blur = 16,
    this.width,
    this.height,
    this.borderWidth = 1.2,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final br = BorderRadius.circular(radius);
    return ClipRRect(
      borderRadius: br,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          width: width,
          height: height,
          padding: padding,
          decoration: BoxDecoration(
            color: gradient == null ? (fill ?? C.glassFill) : null,
            gradient: gradient,
            borderRadius: br,
            border: Border.all(color: borderColor ?? C.glassBorder, width: borderWidth),
          ),
          child: child,
        ),
      ),
    );
  }
}

class GlassIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final Color color;
  const GlassIconButton({super.key, required this.icon, this.onTap, this.size = 46, this.color = Colors.white});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Glass(
        radius: size,
        width: size,
        height: size,
        fill: const Color(0x33FFFFFF),
        child: Icon(icon, color: color, size: size * 0.5),
      ),
    );
  }
}

class GlassPill extends StatelessWidget {
  final String label;
  final bool selected;
  final Widget? leading;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double fontSize;
  const GlassPill({
    super.key,
    required this.label,
    this.selected = false,
    this.leading,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
    this.fontSize = 16,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Glass(
        radius: 30,
        fill: selected ? const Color(0xE6FFFFFF) : const Color(0x40FFFFFF),
        padding: padding,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (leading != null) ...[leading!, const SizedBox(width: 8)],
          Text(label, style: ts(fontSize, FontWeight.w800, selected ? C.violetDeep : C.violetDeep.withOpacity(0.85))),
        ]),
      ),
    );
  }
}

/// Soft gradient round button (the "+" and send buttons).
class GradientCircle extends StatelessWidget {
  final IconData icon;
  final double size;
  final VoidCallback? onTap;
  const GradientCircle({super.key, required this.icon, this.size = 52, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
              colors: [Color(0xFF9B6BFF), Color(0xFF6C63F2)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          boxShadow: const [BoxShadow(color: Color(0x557B4DFF), blurRadius: 14, offset: Offset(0, 5))],
          border: Border.all(color: Colors.white.withOpacity(0.5), width: 1.2),
        ),
        child: Icon(icon, color: Colors.white, size: size * 0.5),
      ),
    );
  }
}

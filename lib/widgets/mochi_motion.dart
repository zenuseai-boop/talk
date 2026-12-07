import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// Press = squash like a mochi, release = jelly wobble (spring overshoot).
class Squish extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double depth;
  final HitTestBehavior behavior;
  const Squish({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.depth = 0.09,
    this.behavior = HitTestBehavior.opaque,
  });

  @override
  State<Squish> createState() => _SquishState();
}

class _SquishState extends State<Squish> with SingleTickerProviderStateMixin {
  static const _spring = SpringDescription(mass: 1, stiffness: 380, damping: 9.5);
  late final AnimationController _c = AnimationController.unbounded(vsync: this, value: 0);

  void _down() => _c.animateTo(1, duration: const Duration(milliseconds: 90), curve: Curves.easeOut);
  void _up() => _c.animateWith(SpringSimulation(_spring, _c.value, 0, _c.velocity));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: widget.behavior,
      onTapDown: (_) => _down(),
      onTapUp: (_) => _up(),
      onTapCancel: _up,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, child) {
          final v = _c.value;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.diagonal3Values(1 + widget.depth * v, 1 - widget.depth * 1.2 * v, 1),
            child: child,
          );
        },
        child: widget.child,
      ),
    );
  }
}

/// New bubble "pops" out of the sender's corner with a soft squash & stretch.
class MochiPop extends StatefulWidget {
  final Widget child;
  final bool animate;
  final Alignment origin;
  const MochiPop({super.key, required this.child, required this.animate, this.origin = Alignment.bottomRight});

  @override
  State<MochiPop> createState() => _MochiPopState();
}

class _MochiPopState extends State<MochiPop> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 720));

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      _c.forward();
    } else {
      _c.value = 1;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (_, child) {
        if (_c.value >= 1) return child!;
        final t = _c.value;
        final sx = 0.35 + 0.65 * Curves.elasticOut.transform(t);
        final sy = 0.35 + 0.65 * Curves.elasticOut.transform(((t - 0.08) / 0.92).clamp(0.0, 1.0));
        return Opacity(
          opacity: math.min(1.0, t * 4),
          child: Transform(
            alignment: widget.origin,
            transform: Matrix4.diagonal3Values(sx, sy, 1),
            child: child,
          ),
        );
      },
    );
  }
}

/// Idle "breathing" for the decorative mochi sprites.
class MochiBreath extends StatefulWidget {
  final Widget child;
  final double amount;
  final Duration period;
  const MochiBreath({super.key, required this.child, this.amount = 0.035, this.period = const Duration(milliseconds: 2600)});

  @override
  State<MochiBreath> createState() => _MochiBreathState();
}

class _MochiBreathState extends State<MochiBreath> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.period)..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) {
          final t = Curves.easeInOut.transform(_c.value);
          return Transform(
            alignment: Alignment.bottomCenter,
            transform: Matrix4.diagonal3Values(1 - widget.amount * 0.5 * t, 1 + widget.amount * t, 1),
            child: child,
          );
        },
      ),
    );
  }
}

/// Soft, bouncy page transition (slight overshoot, like a mochi settling).
class MochiPageRoute<T> extends PageRouteBuilder<T> {
  MochiPageRoute({required WidgetBuilder builder})
      : super(
          transitionDuration: const Duration(milliseconds: 460),
          reverseTransitionDuration: const Duration(milliseconds: 260),
          pageBuilder: (context, _, __) => builder(context),
          transitionsBuilder: (context, anim, sec, child) {
            final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn);
            return FadeTransition(
              opacity: CurvedAnimation(parent: anim, curve: const Interval(0, 0.6, curve: Curves.easeOut)),
              child: ScaleTransition(scale: Tween<double>(begin: 0.93, end: 1).animate(curved), child: child),
            );
          },
        );
}

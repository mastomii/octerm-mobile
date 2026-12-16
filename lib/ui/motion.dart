import 'package:flutter/material.dart';

/// Motion on the desktop's scale (src/motion.rs): short, eased, never in the way.
abstract final class Motion {
  /// Press feedback and small swaps.
  static const fast = Duration(milliseconds: 120);

  /// Selection, icons, panels opening.
  static const medium = Duration(milliseconds: 200);

  /// Dialogs, pages and list entrances.
  static const slow = Duration(milliseconds: 260);

  /// Cubic ease-out: quick start, soft landing.
  static const curve = Curves.easeOutCubic;
  static const curveIn = Curves.easeInCubic;
}

/// An icon that turns into the next one when [icon] changes: the old one spins and shrinks away
/// while the new one grows in. Colour changes glide.
class SwapIcon extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final double? size;
  const SwapIcon(this.icon, {super.key, this.color, this.size});

  @override
  Widget build(BuildContext context) {
    // Without a colour of its own it takes the surrounding icon colour (a navigation bar's selected
    // and plain colours, say), and still glides between them.
    final target = color ?? IconTheme.of(context).color ?? const Color(0xFF888888);
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: target),
      duration: Motion.medium,
      curve: Motion.curve,
      builder: (_, c, _) => AnimatedSwitcher(
        duration: Motion.medium,
        switchInCurve: Motion.curve,
        switchOutCurve: Motion.curveIn,
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: ScaleTransition(
            scale: Tween(begin: 0.5, end: 1.0).animate(a),
            child: RotationTransition(turns: Tween(begin: -0.15, end: 0.0).animate(a), child: child),
          ),
        ),
        child: Icon(icon, key: ValueKey(icon), color: c, size: size),
      ),
    );
  }
}

/// Fades and lifts [child] in the first time it is shown; [index] staggers items of a list.
class Entrance extends StatelessWidget {
  final int index;
  final Widget child;
  final double lift;
  const Entrance({super.key, this.index = 0, this.lift = 14, required this.child});

  static const _step = 28; // ms between neighbours

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
    final delay = _step * index.clamp(0, 10);
    final total = Motion.slow.inMilliseconds + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: Motion.curve),
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, (1 - t) * lift), child: child),
      ),
      child: child,
    );
  }
}

/// Pops [child] in from a smaller size the first time it shows: a chip just added, a badge.
class PopIn extends StatelessWidget {
  final Widget child;
  const PopIn({super.key, required this.child});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Motion.slow,
        curve: Curves.easeOutBack,
        builder: (_, t, child) => Opacity(opacity: t.clamp(0.0, 1.0), child: Transform.scale(scale: 0.6 + 0.4 * t, child: child)),
        child: child,
      );
}

/// Shrinks a touch while pressed, like a physical button.
class PressScale extends StatefulWidget {
  final Widget Function(BuildContext context, ValueChanged<bool> onHighlight) builder;
  final double scale;
  const PressScale({super.key, required this.builder, this.scale = 0.975});

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool down = false;

  @override
  Widget build(BuildContext context) => AnimatedScale(
        scale: down ? widget.scale : 1,
        duration: down ? Motion.fast : Motion.medium,
        curve: Motion.curve,
        child: widget.builder(context, (v) {
          if (v != down && mounted) setState(() => down = v);
        }),
      );
}

/// Cross-fades between whatever [child] is now and what it was, keyed by [id]: loading → list,
/// empty → content, one mode → another.
class FadeSwap extends StatelessWidget {
  final Object id;
  final Widget child;
  final Alignment alignment;
  const FadeSwap({super.key, required this.id, required this.child, this.alignment = Alignment.topCenter});

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: Motion.slow,
        switchInCurve: Motion.curve,
        switchOutCurve: Motion.curveIn,
        layoutBuilder: (current, previous) => Stack(alignment: alignment, children: [...previous, ?current]),
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(position: Tween(begin: const Offset(0, 0.015), end: Offset.zero).animate(a), child: child),
        ),
        child: KeyedSubtree(key: ValueKey(id), child: child),
      );
}

/// Grows [child] in from nothing when it appears and shrinks it away when it goes (null): bars and
/// panels that come and go.
class Reveal extends StatelessWidget {
  final Widget? child;
  const Reveal({super.key, this.child});

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: Motion.medium,
        switchInCurve: Motion.curve,
        switchOutCurve: Motion.curveIn,
        transitionBuilder: (c, a) => SizeTransition(sizeFactor: a, alignment: Alignment.topCenter, child: FadeTransition(opacity: a, child: c)),
        child: child == null ? const SizedBox(key: ValueKey(false), width: double.infinity) : KeyedSubtree(key: const ValueKey(true), child: child!),
      );
}

/// Dialogs that scale up from 92 % while they fade in, instead of only fading.
Future<T?> showAppDialog<T>({required BuildContext context, required WidgetBuilder builder, bool barrierDismissible = true}) {
  final label = MaterialLocalizations.of(context).modalBarrierDismissLabel;
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: label,
    barrierColor: Colors.black54,
    transitionDuration: Motion.slow,
    pageBuilder: (ctx, _, _) => SafeArea(child: Builder(builder: builder)),
    transitionBuilder: (ctx, a, _, child) {
      final c = CurvedAnimation(parent: a, curve: Motion.curve, reverseCurve: Motion.curveIn);
      return FadeTransition(
        opacity: c,
        child: ScaleTransition(scale: Tween(begin: 0.92, end: 1.0).animate(c), child: child),
      );
    },
  );
}

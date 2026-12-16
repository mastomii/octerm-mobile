import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The Octerm mark, drawn from the same paths as the desktop's docs/brand/icon-*.svg: a mint
/// jellyfish whose head carries a `>_` prompt cut out of it.
abstract final class Brand {
  static const mint = Color(0xFF2FE39B);

  /// For light backgrounds: about 4:1 on white, where [mint] is only 1.5:1.
  static const mintDeep = Color(0xFF0A8A5C);

  /// The app icon's tile, and the prompt on it.
  static const tile = Color(0xFF1A1D23);
}

/// The mark at [size]. [alive] lets the tentacles sway and the cursor blink (splash, empty states).
class OctermMark extends StatefulWidget {
  final double size;
  final bool alive;
  final Color? color;
  const OctermMark({super.key, this.size = 28, this.alive = false, this.color});

  @override
  State<OctermMark> createState() => _OctermMarkState();
}

class _OctermMarkState extends State<OctermMark> with SingleTickerProviderStateMixin {
  AnimationController? _c;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(OctermMark old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.alive && _c == null) {
      _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();
    } else if (!widget.alive && _c != null) {
      _c!.dispose();
      _c = null;
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = widget.color ?? (dark ? Brand.mint : Brand.mintDeep);
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final c = _c;
    Widget paint(double t) => CustomPaint(size: Size.square(widget.size), painter: MarkPainter(color: color, phase: t, alive: c != null && !still));
    return Semantics(
      label: 'Octerm',
      image: true,
      child: c == null || still ? paint(0) : AnimatedBuilder(animation: c, builder: (_, _) => paint(c.value)),
    );
  }
}

/// Paints the mark into a square. With [tile] it sits on the app icon's dark tile.
class MarkPainter extends CustomPainter {
  final Color color;
  final double phase;
  final bool alive;
  final bool tile;
  const MarkPainter({required this.color, this.phase = 0, this.alive = false, this.tile = false});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 100;
    canvas.save();
    canvas.scale(s);
    if (tile) {
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 100, 100), const Radius.circular(22)), Paint()..color = Brand.tile);
      // icon-dark.svg: translate(19 17.5) scale(.62)
      canvas.translate(19, 17.5);
      canvas.scale(0.62);
    } else {
      // The mark spans x 10–90, y 10–92: centre it.
      canvas.translate(0, -1);
    }
    canvas.saveLayer(const Rect.fromLTWH(0, 0, 100, 100), Paint());
    final fill = Paint()
      ..color = color
      ..isAntiAlias = true;
    // Head: a half dome with rounded lower corners.
    final head = Path()
      ..moveTo(10, 50)
      ..arcToPoint(const Offset(90, 50), radius: const Radius.circular(40))
      ..lineTo(90, 54)
      ..quadraticBezierTo(90, 62, 82, 62)
      ..lineTo(18, 62)
      ..quadraticBezierTo(10, 62, 10, 54)
      ..close();
    final bob = alive ? math.sin(phase * 2 * math.pi) * 1.2 : 0.0;
    canvas.save();
    canvas.translate(0, bob);
    canvas.drawPath(head, fill);
    canvas.restore();
    // Tentacles: outer ones 29 long, inner ones 37; alive, each sways on its own beat.
    const xs = [22.0, 38.0, 54.0, 70.0];
    const ls = [29.0, 37.0, 37.0, 29.0];
    for (var i = 0; i < 4; i++) {
      final wave = alive ? math.sin((phase + i * 0.18) * 2 * math.pi) : 0.0;
      final len = ls[i] + wave * 2.2;
      final dx = alive ? math.sin((phase + i * 0.18 + 0.25) * 2 * math.pi) * 0.9 : 0.0;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(xs[i] + dx, 55 + bob * 0.6, 8, len), const Radius.circular(4)), fill);
    }
    // The prompt, cut out of the head.
    final cut = Paint()
      ..blendMode = BlendMode.clear
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.save();
    canvas.translate(0, bob);
    canvas.drawPath(Path()
      ..moveTo(34, 31)
      ..lineTo(42, 38)
      ..lineTo(34, 45), cut);
    // The cursor blinks: on for most of the beat.
    final cursorOn = !alive || (phase % 0.5) < 0.32;
    if (cursorOn) canvas.drawLine(const Offset(48, 45), const Offset(60, 45), cut);
    canvas.restore();
    canvas.restore(); // layer
    canvas.restore();
  }

  @override
  bool shouldRepaint(MarkPainter old) => old.color != color || old.phase != phase || old.alive != alive || old.tile != tile;
}

/// The mark followed by the "Octerm" word, as in the desktop's header.
class OctermLockup extends StatelessWidget {
  final double size;
  const OctermLockup({super.key, this.size = 26});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).colorScheme.onSurface;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      OctermMark(size: size),
      SizedBox(width: size * 0.3),
      Text.rich(
        TextSpan(children: [
          TextSpan(text: 'Oc', style: TextStyle(color: text)),
          TextSpan(text: 'term', style: TextStyle(color: dark ? Brand.mint : Brand.mintDeep)),
        ]),
        style: TextStyle(fontFamily: 'SpaceGrotesk', fontWeight: FontWeight.w600, fontSize: size * 0.78, letterSpacing: -0.3),
      ),
    ]);
  }
}

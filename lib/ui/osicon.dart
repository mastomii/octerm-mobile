import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Small vector marks for the operating systems a server reports, drawn on a 24×24 grid in one
/// colour (a port of the desktop's `osicon.rs`, so both apps show the same marks).
class OsIcon {
  /// The family for an `/etc/os-release` ID (or `uname -s`), or null when there is no mark.
  static String? family(String os) {
    switch (os.trim().toLowerCase()) {
      case 'ubuntu' || 'pop' || 'elementary' || 'linuxmint' || 'zorin':
        return 'ubuntu';
      case 'debian' || 'devuan' || 'kali' || 'parrot':
        return 'debian';
      case 'raspbian':
        return 'raspbian';
      case 'fedora':
        return 'fedora';
      case 'centos' || 'rhel' || 'rocky' || 'almalinux' || 'ol' || 'amzn' || 'cloudlinux':
        return 'rhel';
      case 'arch' || 'endeavouros' || 'garuda' || 'artix':
        return 'arch';
      case 'manjaro' || 'manjaro-arm':
        return 'manjaro';
      case 'alpine':
        return 'alpine';
      case 'opensuse' || 'opensuse-leap' || 'opensuse-tumbleweed' || 'sles' || 'suse':
        return 'suse';
      case 'nixos':
        return 'nixos';
      case 'gentoo' || 'void' || 'slackware' || 'linux' || 'clear-linux-os':
        return 'linux';
      case 'freebsd' || 'openbsd' || 'netbsd' || 'dragonfly':
        return 'bsd';
      case 'macos' || 'darwin':
        return 'macos';
      case 'windows':
        return 'windows';
    }
    return null;
  }

  static Color color(String family) => Color(0xFF000000 |
      switch (family) {
        'ubuntu' => 0xE95420,
        'debian' => 0xD70A53,
        'raspbian' => 0xC51A4A,
        'fedora' => 0x51A2DA,
        'rhel' => 0x10B981,
        'arch' => 0x1793D1,
        'manjaro' => 0x35BF5C,
        'alpine' => 0x2F7FB6,
        'suse' => 0x73BA25,
        'nixos' => 0x7EBAE4,
        'linux' => 0xE5B53A,
        'bsd' => 0xD03A37,
        'macos' => 0xA1A1AA,
        'windows' => 0x0A84E0,
        _ => 0x3DDC97,
      });

  static String name(String family) => switch (family) {
        'ubuntu' => 'Ubuntu',
        'debian' => 'Debian',
        'raspbian' => 'Raspberry Pi OS',
        'fedora' => 'Fedora',
        'rhel' => 'Red Hat family',
        'arch' => 'Arch Linux',
        'manjaro' => 'Manjaro',
        'alpine' => 'Alpine',
        'suse' => 'openSUSE',
        'nixos' => 'NixOS',
        'linux' => 'Linux',
        'bsd' => 'BSD',
        'macos' => 'macOS',
        'windows' => 'Windows',
        _ => '',
      };

  static const families = ['ubuntu', 'debian', 'raspbian', 'fedora', 'rhel', 'arch', 'manjaro', 'alpine', 'suse', 'nixos', 'linux', 'bsd', 'macos', 'windows'];
}

/// The mark of [family] in [color]; [bg] is the colour under it, used for cut-outs.
class OsMark extends StatelessWidget {
  final String family;
  final double size;
  final Color? color;
  final Color bg;
  const OsMark(this.family, {super.key, this.size = 20, this.color, required this.bg});

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: OsMarkPainter(family, color ?? OsIcon.color(family), bg)),
      );
}

class OsMarkPainter extends CustomPainter {
  final String family;
  final Color c;
  final Color bg;
  OsMarkPainter(this.family, this.c, this.bg);

  static const _amber = Color(0xFFF5B02E);

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.width, size.height);
    final s = side / 24.0;
    canvas.save();
    canvas.translate((size.width - side) / 2, (size.height - side) / 2);
    canvas.scale(s);
    Paint fill(Color col) => Paint()
      ..color = col
      ..isAntiAlias = true;
    Paint stroke(Color col, double w) => Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    void disc(double x, double y, double r, Color col) => canvas.drawCircle(Offset(x, y), r, fill(col));
    void ring(double x, double y, double r, double w, Color col) => canvas.drawCircle(Offset(x, y), r, stroke(col, w));
    void poly(List<(double, double)> pts, Color col) {
      final p = Path()..moveTo(pts.first.$1, pts.first.$2);
      for (final q in pts.skip(1)) {
        p.lineTo(q.$1, q.$2);
      }
      canvas.drawPath(p..close(), fill(col));
    }

    void path(List<(double, double)> pts, double w, Color col) {
      final p = Path()..moveTo(pts.first.$1, pts.first.$2);
      for (final q in pts.skip(1)) {
        p.lineTo(q.$1, q.$2);
      }
      canvas.drawPath(p, stroke(col, w));
    }

    List<(double, double)> arc(double cx, double cy, double r, double a0, double a1, int n) => [
          for (var i = 0; i <= n; i++)
            (cx + r * math.cos((a0 + (a1 - a0) * i / n) * math.pi / 180), cy + r * math.sin((a0 + (a1 - a0) * i / n) * math.pi / 180)),
        ];
    void rect(double x, double y, double w, double h, double r, Color col) =>
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)), fill(col));
    void ellipse(double cx, double cy, double rx, double ry, Color col) =>
        canvas.drawOval(Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2), fill(col));

    switch (family) {
      case 'ubuntu':
        ring(12, 12, 6.6, 2.4, c);
        for (final a in [0.0, 120.0, 240.0]) {
          final r = a * math.pi / 180;
          final (x, y) = (12 + 8.2 * math.cos(r), 12 + 8.2 * math.sin(r));
          disc(x, y, 3.6, bg);
          disc(x, y, 2.4, c);
        }
      case 'debian':
        const n = 60;
        path([
          for (var i = 0; i <= n; i++)
            (() {
              final t = i / n;
              final a = (-40 + 560 * t) * math.pi / 180;
              final r = 8.6 - 6.2 * t;
              return (12 + r * math.cos(a), 12 - r * math.sin(a));
            })(),
        ], 2.4, c);
      case 'raspbian':
        for (final (x, y) in [(12.0, 9.5), (8.6, 12.4), (15.4, 12.4), (10.2, 16.2), (13.8, 16.2), (12.0, 19.2)]) {
          disc(x, y, 2.6, c);
        }
        poly([(12, 6.5), (7, 3), (10, 6.8)], c);
        poly([(12, 6.5), (17, 3), (14, 6.8)], c);
      case 'fedora':
        disc(12, 12, 9.5, c);
        path([(12.6, 18.2), (12.6, 9.2), ...arc(15.2, 9.2, 2.6, 180, 330, 10)], 2.2, bg);
        path([(9.4, 12.6), (15.4, 12.6)], 2.2, bg);
      case 'rhel':
        for (final (dx, dy) in [(-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0)]) {
          final cx = 12 + dx * 4.4, cy = 12 + dy * 4.4;
          poly([(cx, cy - 3.6), (cx + 3.6, cy), (cx, cy + 3.6), (cx - 3.6, cy)], c);
        }
      case 'arch':
        poly([(12, 2.5), (21.5, 21), (2.5, 21)], c);
        poly([(12, 13.5), (15.6, 21.2), (8.4, 21.2)], bg);
      case 'manjaro':
        rect(3.5, 3.5, 6.5, 17, 0.6, c);
        rect(11, 3.5, 9.5, 6.5, 0.6, c);
        rect(11, 11.5, 4, 9, 0.6, c);
        rect(16.5, 11.5, 4, 9, 0.6, c);
      case 'alpine':
        poly([(9, 5), (16.5, 19.5), (1.5, 19.5)], c);
        poly([(16, 9), (22.5, 19.5), (9.5, 19.5)], c);
        path([(6, 13.6), (9, 10.8), (11, 12.6)], 1.6, bg);
      case 'suse':
        rect(3, 7, 16, 10.5, 5, c);
        disc(17.5, 10.5, 3.6, bg);
        disc(17.5, 10.5, 2, c);
        path([(5, 17), (5, 20)], 1.8, c);
        path([(13, 17), (13, 20)], 1.8, c);
      case 'nixos':
        for (var k = 0; k < 6; k++) {
          final a = (k * 60 + 30) * math.pi / 180;
          final (x0, y0) = (12 + 2.2 * math.cos(a), 12 + 2.2 * math.sin(a));
          final (x1, y1) = (12 + 9 * math.cos(a), 12 + 9 * math.sin(a));
          path([(x0, y0), (x1, y1)], 2.4, c);
          final b = a + 1.05;
          path([(x1, y1), (x1 + 3 * math.cos(b), y1 + 3 * math.sin(b))], 2, c);
        }
      case 'linux':
        ellipse(12, 12.5, 7, 9.5, c);
        ellipse(12, 15, 4.6, 6, bg);
        disc(9.9, 8, 1.2, bg);
        disc(14.1, 8, 1.2, bg);
        poly([(10.6, 10.4), (13.4, 10.4), (12, 12.4)], _amber);
        ellipse(9, 21.6, 2.8, 1.3, _amber);
        ellipse(15, 21.6, 2.8, 1.3, _amber);
      case 'bsd':
        disc(12, 13, 8, c);
        poly([(4, 9), (3, 2.5), (8.5, 6)], c);
        poly([(20, 9), (21, 2.5), (15.5, 6)], c);
        disc(9.5, 11.5, 1.4, bg);
        disc(14.5, 11.5, 1.4, bg);
      case 'macos':
        disc(9, 13.5, 6.2, c);
        disc(15, 13.5, 6.2, c);
        ellipse(12, 17, 7, 4.6, c);
        disc(21.4, 12.2, 3.6, bg);
        disc(12, 7.6, 2, bg);
        poly([(12.2, 6.6), (14.6, 2.2), (16.2, 2), (13.8, 6.4)], c);
      case 'windows':
        const g = 1.4, h = (20 - g) / 2;
        for (final (x, y) in [(2.0, 2.0), (2 + h + g, 2.0), (2.0, 2 + h + g), (2 + h + g, 2 + h + g)]) {
          rect(x, y, h, h, 1, c);
        }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(OsMarkPainter old) => old.family != family || old.c != c || old.bg != bg;
}

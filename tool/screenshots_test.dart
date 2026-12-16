// Writes the README screenshots and the Google Play graphics from demo data, so no real server
// name or address ever ends up in a picture. Run after changing a screen:
//
//   flutter test tool/screenshots_test.dart
//
// docs/screenshots/<name>-dark.png / -light.png       README (648 × 1296)
// fastlane/metadata/android/<locale>/images/            Play: icon.png (512), featureGraphic.png
//                                                       (1024 × 500), phoneScreenshots/*.png
//                                                       (1080 × 1920, captioned)
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/app_state.dart';
import 'package:octerm_mobile/lock.dart';
import 'package:octerm_mobile/main.dart';
import 'package:octerm_mobile/model.dart';
import 'package:octerm_mobile/ssh/session.dart';
import 'package:octerm_mobile/sync/sync.dart';
import 'package:octerm_mobile/ui/brand.dart';
import 'package:octerm_mobile/ui/dialogs.dart';
import 'package:octerm_mobile/ui/home.dart';
import 'package:octerm_mobile/ui/host_form.dart';
import 'package:octerm_mobile/ui/servers_page.dart';
import 'package:octerm_mobile/ui/sync_page.dart';
import 'package:octerm_mobile/ui/terminal_page.dart';

/// A phone of 1080 × 2160 px at 2.625 px per point.
const _px = Size(1080, 2160);
const _dpr = 2.625;

/// [AppState] with the demo data and no disk, network or timers.
class DemoState extends AppState {
  @override
  Future<void> loadDevices() async {}
}

const _day = 86400000;

DemoState demo(String theme) {
  final now = DateTime.now().millisecondsSinceEpoch;
  final s = DemoState()
    ..ui = DialogSessionUi(navigatorKey)
    ..loaded = true;
  s.db = Db()
    ..settings = (Settings()..theme = theme)
    ..groups = [
      Group(id: 'g-prod', name: 'Production', username: 'deploy', keyId: 'k-1'),
      Group(id: 'g-stage', name: 'Staging', username: 'deploy', keyId: 'k-1'),
      Group(id: 'g-lab', name: 'Home lab'),
    ]
    ..keys = [SshKey(id: 'k-1', label: 'pixel-9', algorithm: 'ED25519', fingerprint: 'SHA256:4mZ7c0q9dQyJ1vPpT8w2kKfS6bX3nR5eLhA0uGiVtYo', public: 'ssh-ed25519 AAAA… pixel-9')]
    ..hosts = [
      Host(id: 'h-1', label: 'web-01', address: '10.0.4.21', username: 'deploy', group: 'g-prod', tags: ['web', 'nginx'], os: 'ubuntu', lastConnected: now - 300000),
      Host(id: 'h-2', label: 'web-02', address: '10.0.4.22', username: 'deploy', group: 'g-prod', tags: ['web', 'nginx'], os: 'ubuntu'),
      Host(id: 'h-3', label: 'db-primary', address: '10.0.6.10', username: 'postgres', group: 'g-prod', tags: ['db'], os: 'debian', keyId: 'k-1'),
      Host(id: 'h-4', label: 'cache', address: '10.0.6.30', group: 'g-prod', tags: ['redis'], os: 'alpine'),
      Host(id: 'h-5', label: 'api-staging', address: 'staging.example.com', group: 'g-stage', tags: ['api'], os: 'fedora'),
      Host(id: 'h-6', label: 'raspberrypi', address: '192.168.1.40', username: 'pi', group: 'g-lab', os: 'raspbian'),
      Host(id: 'h-7', label: 'nas', address: '192.168.1.10', username: 'admin', group: 'g-lab', os: 'bsd'),
      Host(id: 'h-8', label: 'bastion', address: 'bastion.example.com', username: 'ops', tags: ['jump'], os: 'rhel', keyId: 'k-1'),
      Host(id: 'h-9', label: 'build-runner', address: '203.0.113.17', username: 'ci', tags: ['ci'], os: 'arch'),
      Host(id: 'h-10', label: 'gpu-box', address: '203.0.113.42', username: 'ml', tags: ['cuda'], os: 'nixos', jumpHostId: 'h-8'),
    ]
    ..snippets = [
      Snippet(id: 's-1', label: 'Follow a service log', script: 'journalctl -u {{service}} -f -n {{lines}}', description: 'Live log of one systemd unit'),
      Snippet(id: 's-2', label: 'Disk usage', script: 'df -h -x tmpfs -x devtmpfs', description: 'Mounted file systems, human sizes'),
      Snippet(id: 's-3', label: 'Reload nginx', script: 'sudo nginx -t && sudo systemctl reload nginx', description: 'Check the config first'),
      Snippet(id: 's-4', label: 'Top memory', script: 'ps aux --sort=-%mem | head -n 15', description: 'The 15 hungriest processes'),
      Snippet(id: 's-5', label: 'Docker cleanup', script: 'docker system prune -f --filter "until={{hours}}h"', description: 'Stopped containers and dangling images'),
    ]
    ..logs = [LogEntry(id: 'l-1', hostId: 'h-1', hostLabel: 'web-01', started: now - 2 * 3600000, ended: now - 2 * 3600000 + 1260000, bytes: 184000)];
  s.sync = SyncState(url: 'https://octerm-sync.example.workers.dev', deviceId: 'd-phone', deviceName: 'Pixel 9', token: 't', key: Uint8List(32), lastOk: now);
  s.syncDevices = [
    SyncDevice('d-desk', 'Workstation-pc', now - 40 * _day, now - 60000, main: true),
    SyncDevice('d-laptop', 'ThinkPad X1', now - 21 * _day, now - 3 * 3600000),
    SyncDevice('d-phone', 'Pixel 9', now - 6 * _day, now),
  ];
  s.syncDevicesLoaded = true;
  s.syncServerVersion = AppState.syncWantVersion;
  return s;
}

const _sshScreen =
    '\x1b[1;32mdeploy@web-01\x1b[0m:\x1b[1;34m~\x1b[0m\$ uptime\r\n'
    ' 14:02:11 up 41 days,  3:17,  1 user,  load 0.18\r\n'
    '\x1b[1;32mdeploy@web-01\x1b[0m:\x1b[1;34m~\x1b[0m\$ systemctl status nginx\r\n'
    '\x1b[1;32m●\x1b[0m nginx.service - A high performance web server\r\n'
    '     Loaded: loaded (/lib/systemd/system/nginx)\r\n'
    '     Active: \x1b[1;32mactive (running)\x1b[0m since Mon 09:12\r\n'
    '   Main PID: 1184 (nginx)\r\n'
    '      Tasks: 5 (limit: 4557)\r\n'
    '     Memory: 9.8M\r\n'
    '\r\n'
    '\x1b[1;32mdeploy@web-01\x1b[0m:\x1b[1;34m~\x1b[0m\$ df -h /\r\n'
    'Filesystem      Size  Used Avail Use% Mounted on\r\n'
    '/dev/sda1        80G   31G   46G  \x1b[33m41%\x1b[0m /\r\n'
    '\x1b[1;32mdeploy@web-01\x1b[0m:\x1b[1;34m~\x1b[0m\$ ls --color /var/www\r\n'
    '\x1b[1;34mapi\x1b[0m  \x1b[1;34mshop\x1b[0m  \x1b[1;34mstatic\x1b[0m  \x1b[1;36mcurrent\x1b[0m  deploy.sh\r\n'
    '\x1b[1;32mdeploy@web-01\x1b[0m:\x1b[1;34m~\x1b[0m\$ tail -n 4 /var/log/nginx/access.log\r\n'
    '\x1b[90m10.0.4.3 "GET /api/health" \x1b[32m200\x1b[90m 12ms\x1b[0m\r\n'
    '\x1b[90m10.0.4.3 "GET /shop/cart" \x1b[32m200\x1b[90m 48ms\x1b[0m\r\n'
    '\x1b[90m10.0.4.9 "POST /api/orders" \x1b[32m201\x1b[90m 95ms\x1b[0m\r\n'
    '\x1b[90m10.0.4.9 "GET /old-page" \x1b[33m301\x1b[90m 2ms\x1b[0m\r\n'
    '\x1b[1;32mdeploy@web-01\x1b[0m:\x1b[1;34m~\x1b[0m\$ ';

const _localScreen =
    '\x1b[1;32mOcterm local terminal\x1b[0m\r\n'
    "The phone's own shell. ~ is kept until\r\nthe app is removed.\r\n\r\n"
    '  ~/storage/shared     phone storage\r\n'
    '  ~/storage/downloads  Downloads\r\n'
    '  ~/.shrc              your aliases\r\n\r\n'
    '\x1b[32m~\x1b[0m \$ ll\r\n'
    'total 12\r\n'
    '-rw------- 1 u0_a223 u0_a223  214 .shrc\r\n'
    'drwx------ 2 u0_a223 u0_a223 4096 notes\r\n'
    'drwx------ 2 u0_a223 u0_a223 4096 storage\r\n'
    '\x1b[32m~\x1b[0m \$ uname -sm\r\n'
    'Linux aarch64\r\n'
    '\x1b[32m~\x1b[0m \$ ping -c 3 10.0.4.21\r\n'
    'PING 10.0.4.21 56(84) bytes of data.\r\n'
    '64 bytes from 10.0.4.21: icmp_seq=1 time=21.4 ms\r\n'
    '64 bytes from 10.0.4.21: icmp_seq=2 time=19.8 ms\r\n'
    '64 bytes from 10.0.4.21: icmp_seq=3 time=20.6 ms\r\n'
    '\r\n--- 10.0.4.21 ping statistics ---\r\n'
    '3 packets transmitted, 3 received, 0% loss\r\n'
    '\x1b[32m~\x1b[0m \$ ';

/// One screen: its file name, Play caption in each language, and how to reach it.
class Screen {
  final String name;
  final Map<String, (String, String)> caption;
  final Future<void> Function(WidgetTester t, DemoState s, AppLock lock) open;
  const Screen(this.name, this.caption, this.open);
}

NavigatorState get _nav => navigatorKey.currentState!;

Future<void> _settle(WidgetTester t, [int ms = 1600]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _terminal(WidgetTester t, DemoState s, TermSession session, String text) async {
  session.state = SessionState.connected;
  s.sessions.add(session);
  _nav.push(MaterialPageRoute(builder: (_) => TerminalPage(initial: session)));
  await _settle(t, 900);
  session.terminal.write(text);
  await _settle(t, 600);
}

final screens = <Screen>[
  Screen('servers', {
    'en-US': ('Your servers, organised', 'Groups, tags, search, and the OS of every server'),
    'id': ('Semua server, rapi', 'Grup, tag, pencarian, dan OS tiap server'),
  }, (t, s, l) async {}),
  Screen(
    'terminal',
    {'en-US': ('A real terminal in your pocket', 'Truecolor, several sessions, the keys a phone lacks'), 'id': ('Terminal sungguhan di saku', 'Truecolor, banyak sesi, tombol yang tak ada di HP')},
    (t, s, l) async {
      final h = s.db.hosts.first;
      await _terminal(t, s, TermSession(s.db.effective(h), s.connector()), _sshScreen);
    },
  ),
  Screen('local', {'en-US': ('A shell on the phone itself', 'Its own home folder, no root needed'), 'id': ('Shell di HP itu sendiri', 'Folder home sendiri, tanpa root')}, (t, s, l) async {
    await _terminal(t, s, TermSession.local(), _localScreen);
  }),
  Screen(
    'server-form',
    {'en-US': ('Keys, jump servers, startup commands', 'Everything the desktop app knows about a server'), 'id': ('Kunci, jump server, perintah awal', 'Semua pengaturan server seperti di desktop')},
    (t, s, l) async {
      _nav.push(MaterialPageRoute(builder: (_) => HostForm(host: s.db.hosts[2])));
    },
  ),
  Screen(
    'commands',
    {'en-US': ('Commands you type often', 'Saved with {{placeholders}}, run on any server'), 'id': ('Perintah yang sering dipakai', 'Simpan dengan {{placeholder}}, jalankan di server mana pun')},
    (t, s, l) async {
      HomeShell.goTo(t.element(find.byType(ServersPage)), 2);
    },
  ),
  Screen('sync', {'en-US': ('Synced with your computer', 'End-to-end encrypted, post-quantum pairing'), 'id': ('Tersinkron dengan komputer', 'Terenkripsi end-to-end, pairing post-quantum')}, (
    t,
    s,
    l,
  ) async {
    _nav.push(MaterialPageRoute(builder: (_) => const SyncPage()));
  }),
  Screen('lock', {'en-US': ('Locked with a PIN or fingerprint', 'Sessions keep running behind the lock'), 'id': ('Dikunci PIN atau sidik jari', 'Sesi tetap jalan di balik kunci')}, (t, s, l) async {
    await t.runAsync(() => l.setPin('2580'));
    l.lockNow();
    await _settle(t, 800);
    await t.tap(find.text('2'));
    await t.tap(find.text('5'));
  }),
];

Future<void> _loadFonts() async {
  Future<void> family(String name, List<String> files) async {
    final l = FontLoader(name);
    for (final f in files) {
      l.addFont(File(f).readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await l.load();
  }

  // Material's few unstyled texts fall back to the system's Roboto, which a test does not have.
  // The app ships Inter at 400 and 600. A phone picks the nearest weight for 500 and 700 (Material's
  // labels); the test font engine shows boxes instead, so it gets SemiBold copies marked 500 and 700.
  for (final name in ['Inter', 'Roboto']) {
    final inter = FontLoader(name);
    for (final f in ['assets/fonts/Inter-Regular.ttf', 'assets/fonts/Inter-SemiBold.ttf']) {
      inter.addFont(File(f).readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    for (final w in [500, 700]) {
      inter.addFont(File('assets/fonts/Inter-SemiBold.ttf').readAsBytes().then((b) => _weighted(b, w)));
    }
    await inter.load();
  }
  await family('SpaceGrotesk', ['assets/fonts/SpaceGrotesk-SemiBold.ttf']);
  await family('CascadiaMono', ['assets/fonts/CascadiaMono.ttf']);
  final root = Platform.environment['FLUTTER_ROOT'] ?? 'C:/flutter/flutter';
  await family('MaterialIcons', ['$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
}

/// A copy of a TrueType font with its OS/2 weight class set to [weight].
ByteData _weighted(Uint8List bytes, int weight) {
  final d = ByteData.sublistView(Uint8List.fromList(bytes));
  final tables = d.getUint16(4);
  for (var i = 0; i < tables; i++) {
    final rec = 12 + 16 * i;
    if (String.fromCharCodes(bytes.sublist(rec, rec + 4)) == 'OS/2') d.setUint16(d.getUint32(rec + 8) + 4, weight);
  }
  return d;
}

Future<void> _png(ui.Image img, String path) async {
  final b = await img.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(b!.buffer.asUint8List());
}

Future<ui.Image> _draw(int w, int h, void Function(Canvas c) paint) {
  final rec = ui.PictureRecorder();
  paint(Canvas(rec));
  return rec.endRecording().toImage(w, h);
}

/// Lays [s] out in [width] and returns the painter, so callers can place what follows below it.
TextPainter _layout(String s, double width, TextStyle style, {TextAlign align = TextAlign.center, int? maxLines}) => TextPainter(
  text: TextSpan(text: s, style: style),
  textDirection: TextDirection.ltr,
  textAlign: align,
  maxLines: maxLines,
  ellipsis: maxLines == null ? null : '…',
)..layout(minWidth: width, maxWidth: width);

const _bgTop = Color(0xFF0E1520), _bgBottom = Color(0xFF06090C);

/// One accent per shot, so the listing reads as a set without every frame looking the same.
const _accents = [Brand.mint, Color(0xFF4EA8FF), Color(0xFF2FE39B), Color(0xFFB98CFF), Color(0xFFFFB454), Color(0xFF4EA8FF), Color(0xFF2FE39B)];

void _background(Canvas c, Size size, {Color accent = Brand.mint, Offset glow = const Offset(0.85, 0.05)}) {
  c.drawRect(Offset.zero & size, Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, size.height), [_bgTop, _bgBottom]));
  // A faint dot grid, like a terminal's cells.
  final dot = Paint()..color = Colors.white.withValues(alpha: 0.045);
  for (var y = 18.0; y < size.height; y += 36) {
    for (var x = 18.0; x < size.width; x += 36) {
      c.drawCircle(Offset(x, y), 1.6, dot);
    }
  }
  final at = Offset(size.width * glow.dx, size.height * glow.dy);
  final r = size.longestSide * 0.62;
  c.drawCircle(at, r, Paint()..shader = ui.Gradient.radial(at, r, [accent.withValues(alpha: 0.22), accent.withValues(alpha: 0)]));
}

/// A phone around [shot]: a lit rim, a black bezel, the punch-hole camera and a soft shadow.
void _phone(Canvas c, ui.Image shot, Rect screen, {Color glow = Brand.mint}) {
  final radius = screen.width * 0.075;
  final scr = RRect.fromRectAndRadius(screen, Radius.circular(radius));
  final body = scr.inflate(screen.width * 0.03);
  c.drawRRect(
    body.shift(Offset(0, screen.width * 0.04)).inflate(4),
    Paint()
      ..color = Colors.black.withValues(alpha: 0.55)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, screen.width * 0.06),
  );
  c.drawRRect(
    body.inflate(screen.width * 0.05),
    Paint()
      ..color = glow.withValues(alpha: 0.10)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, screen.width * 0.09),
  );
  c.drawRRect(
    body,
    Paint()..shader = ui.Gradient.linear(body.outerRect.topLeft, body.outerRect.bottomRight, [const Color(0xFF3A4452), const Color(0xFF151A21), const Color(0xFF2A323D)], [0, 0.55, 1]),
  );
  c.drawRRect(body.deflate(screen.width * 0.008), Paint()..color = const Color(0xFF020304));
  c.save();
  c.clipRRect(scr);
  c.drawImageRect(shot, Rect.fromLTWH(0, 0, shot.width.toDouble(), shot.height.toDouble()), screen, Paint()..filterQuality = FilterQuality.high);
  c.restore();
  c.drawCircle(Offset(screen.center.dx, screen.top + screen.width * 0.035), screen.width * 0.014, Paint()..color = const Color(0xFF020304));
}

/// The screenshot as a phone under a numbered label, a title and a line of text, for the Play
/// listing. Everything is measured, so a title on two lines pushes the rest down.
Future<ui.Image> _framed(ui.Image shot, (String, String) caption, {required int index, required String label}) => _draw(1080, 1920, (c) {
  final accent = _accents[index % _accents.length];
  _background(c, const Size(1080, 1920), accent: accent, glow: Offset(index.isEven ? 0.85 : 0.15, 0.04));
  var y = 92.0;
  final kicker = _layout('${(index + 1).toString().padLeft(2, '0')}  ·  ${label.toUpperCase()}', 960, TextStyle(fontFamily: 'CascadiaMono', fontSize: 28, color: accent, letterSpacing: 3));
  kicker.paint(c, Offset(60, y));
  y += kicker.height + 22;
  final title = _layout(caption.$1, 960, const TextStyle(fontFamily: 'SpaceGrotesk', fontWeight: FontWeight.w600, fontSize: 70, color: Colors.white, letterSpacing: -1.2, height: 1.08), maxLines: 2);
  title.paint(c, Offset(60, y));
  y += title.height + 20;
  final sub = _layout(caption.$2, 900, TextStyle(fontFamily: 'Inter', fontSize: 34, color: Colors.white.withValues(alpha: 0.64), height: 1.3), maxLines: 2);
  sub.paint(c, Offset(90, y));
  y += sub.height + 72;
  // The phone runs off the bottom edge, as if held up to the reader.
  const w = 760.0;
  _phone(c, shot, Rect.fromLTWH((1080 - w) / 2, y, w, w * shot.height / shot.width), glow: accent);
});

Future<ui.Image> _scaled(ui.Image shot, int w, int h) => _draw(w, h, (c) {
  c.drawImageRect(shot, Rect.fromLTWH(0, 0, shot.width.toDouble(), shot.height.toDouble()), Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..filterQuality = FilterQuality.high);
});

Future<ui.Image> _icon() => _draw(512, 512, (c) {
  // Play masks the icon itself, so the tile fills the square.
  c.drawRect(const Rect.fromLTWH(0, 0, 512, 512), Paint()..color = Brand.tile);
  const MarkPainter(color: Brand.mint, tile: true).paint(c, const Size.square(512));
});

/// 1024 × 500: the mark, the name and the tagline on the left; two phones leaning in on the right.
Future<ui.Image> _feature(ui.Image back, ui.Image front, String tagline) => _draw(1024, 500, (c) {
  _background(c, const Size(1024, 500), glow: const Offset(0.78, 0.5));
  void tilted(ui.Image shot, Offset centre, double angle, double w) {
    c.save();
    c.translate(centre.dx, centre.dy);
    c.rotate(angle);
    final h = w * shot.height / shot.width;
    _phone(c, shot, Rect.fromLTWH(-w / 2, -h / 2, w, h));
    c.restore();
  }

  tilted(back, const Offset(905, 300), 0.16, 196);
  tilted(front, const Offset(745, 270), -0.10, 220);
  const markSize = 92.0;
  c.save();
  c.translate(60, 86);
  const MarkPainter(color: Brand.mint).paint(c, const Size.square(markSize));
  c.restore();
  final word = TextPainter(
    text: const TextSpan(
      children: [
        TextSpan(
          text: 'Oc',
          style: TextStyle(color: Colors.white),
        ),
        TextSpan(
          text: 'term',
          style: TextStyle(color: Brand.mint),
        ),
      ],
      style: TextStyle(fontFamily: 'SpaceGrotesk', fontWeight: FontWeight.w600, fontSize: 76, letterSpacing: -1.5),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  word.paint(c, Offset(60 + markSize + 18, 86 + (markSize - word.height) / 2));
  final tag = _layout(
    tagline,
    500,
    TextStyle(fontFamily: 'Inter', fontSize: 28, color: Colors.white.withValues(alpha: 0.74), height: 1.35),
    align: TextAlign.left,
    maxLines: 3,
  );
  tag.paint(c, const Offset(64, 86 + markSize + 40));
  final chip = _layout(
    r'$ ssh · sftp · sync',
    500,
    const TextStyle(fontFamily: 'CascadiaMono', fontSize: 20, color: Brand.mint, letterSpacing: 1.5),
    align: TextAlign.left,
  );
  chip.paint(c, Offset(64, 86 + markSize + 40 + tag.height + 28));
});

/// The label above each Play caption, by screen and language.
const _labels = {
  'en-US': {'servers': 'Servers', 'terminal': 'SSH', 'local': 'Local shell', 'server-form': 'Setup', 'commands': 'Snippets', 'sync': 'Sync', 'lock': 'Security'},
  'id': {'servers': 'Server', 'terminal': 'SSH', 'local': 'Shell lokal', 'server-form': 'Pengaturan', 'commands': 'Perintah', 'sync': 'Sinkron', 'lock': 'Keamanan'},
};

const _taglines = {'en-US': 'SSH terminal, SFTP and a local shell, synced end-to-end with your computer.', 'id': 'Terminal SSH, SFTP dan shell lokal, tersinkron end-to-end dengan komputer.'};

void main() {
  // ignore: invalid_use_of_visible_for_testing_member
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('write screenshots and Play graphics', (t) async {
    holdSplash.value = false;
    await t.runAsync(_loadFonts);
    // No wakelock in a test: answer its channel with an empty success.
    t.binding.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (_) async => const StandardMessageCodec().encodeMessage(<Object?>[null]),
    );
    t.view.physicalSize = _px;
    t.view.devicePixelRatio = _dpr;
    t.view.padding = FakeViewPadding.zero;
    t.view.viewPadding = FakeViewPadding.zero;
    addTearDown(t.view.reset);
    final shots = <String, ui.Image>{};

    for (final theme in ['dark', 'light']) {
      for (final sc in screens) {
        await t.pumpWidget(const SizedBox());
        final s = demo(theme);
        // ignore: invalid_use_of_visible_for_testing_member
        FlutterSecureStorage.setMockInitialValues({});
        final lock = AppLock();
        await t.runAsync(lock.load);
        final key = GlobalKey();
        await t.pumpWidget(
          RepaintBoundary(
            key: key,
            child: OctermApp(state: s, lock: lock),
          ),
        );
        await _settle(t, 1200);
        await sc.open(t, s, lock);
        await _settle(t);
        final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final img = (await t.runAsync(() => boundary.toImage(pixelRatio: _dpr)))!;
        shots['${sc.name}-$theme'] = img;
        await t.runAsync(() async => _png(await _scaled(img, 648, 1296), 'docs/screenshots/${sc.name}-$theme.png'));
        for (final x in s.sessions) {
          x.dispose();
        }
        s.sessions.clear();
        await t.pumpWidget(const SizedBox());
        await _settle(t, 300);
      }
    }

    await t.runAsync(() async {
      for (final locale in ['en-US', 'id']) {
        final dir = 'fastlane/metadata/android/$locale/images';
        await _png(await _icon(), '$dir/icon.png');
        await _png(await _feature(shots['servers-dark']!, shots['terminal-dark']!, _taglines[locale]!), '$dir/featureGraphic.png');
        for (final (i, sc) in screens.indexed) {
          await _png(await _framed(shots['${sc.name}-dark']!, sc.caption[locale]!, index: i, label: _labels[locale]![sc.name]!), '$dir/phoneScreenshots/${i + 1}_${sc.name}.png');
        }
      }
    });
  });
}

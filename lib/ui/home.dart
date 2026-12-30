import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../main.dart';
import 'brand.dart';
import 'dialogs.dart';
import 'lock_screen.dart';
import 'more_page.dart';
import 'motion.dart';
import 'servers_page.dart';
import 'sessions_page.dart';
import 'snippets_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  static void goTo(BuildContext context, int tab) => context.findAncestorStateOfType<_HomeShellState>()?.go(tab);

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  int tab = 0;

  static const _updates = MethodChannel('octerm/updates');
  static const _storage = FlutterSecureStorage();
  static const _announced = 'octerm.announced_update';
  DateTime? _checkedAt;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (defaultTargetPlatform == TargetPlatform.android && ModalRoute.isCurrentOf(context) == true && !LockScope.of(context).locked) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkForUpdate());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && defaultTargetPlatform == TargetPlatform.android) _checkForUpdate();
  }

  bool get _canPrompt => mounted && WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
      ModalRoute.of(context)?.isCurrent == true && !LockScope.read(context).locked && AppScope.read(context).sessions.isEmpty;

  // Android keeps this screen alive between visits. Only prompt from an idle, unlocked home.
  Future<void> _checkForUpdate() async {
    if (_checking || !_canPrompt) return;
    if (_checkedAt != null && DateTime.now().difference(_checkedAt!) < const Duration(hours: 6)) return;
    _checking = true;
    try {
      final version = await _updates.invokeMethod<int>('check');
      final seen = version == null ? null : await _storage.read(key: _announced);
      if (!mounted || !_canPrompt) return;
      _checkedAt = DateTime.now();
      if (version == null || version <= (int.tryParse(seen ?? '') ?? 0)) return;
      final answer = showAppDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Center(child: OctermMark(size: 36)),
          title: const Text('Octerm update available'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Open Google Play')),
          ],
        ),
      );
      // Record the offer even if it is dismissed with Back or the app is closed.
      await _storage.write(key: _announced, value: '$version').onError<PlatformException>((_, _) {});
      if (await answer == true && mounted) {
        final opened = await _updates.invokeMethod<bool>('open');
        if (mounted && opened != true) toast(context, 'Could not open Google Play.');
      }
    } on PlatformException {
      // Updates are optional, including when Play or secure storage is unavailable.
    } on MissingPluginException {
      // No Play Store integration on this platform.
    } finally {
      _checking = false;
    }
  }

  /// Switching tabs fades the new one in and lifts it a little; the others keep their state.
  late final _fade = AnimationController(vsync: this, duration: Motion.slow, value: 1);

  void go(int t) {
    if (t == tab) return;
    setState(() => tab = t);
    _fade.forward(from: 0);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final live = s.sessions.length;
    final a = CurvedAnimation(parent: _fade, curve: Motion.curve);
    // The same widget for a destination's plain and selected icon, so the swap animates.
    Widget icon(int i, IconData off, IconData on) => SwapIcon(tab == i ? on : off);
    return Scaffold(
      body: FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.012), end: Offset.zero).animate(a),
          child: IndexedStack(index: tab, children: [ServersPage(active: tab == 0), const SessionsPage(), const SnippetsPage(), const MorePage()]),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: go,
        animationDuration: Motion.slow,
        destinations: [
          NavigationDestination(icon: icon(0, Icons.dns_outlined, Icons.dns_rounded), selectedIcon: icon(0, Icons.dns_outlined, Icons.dns_rounded), label: 'Servers'),
          NavigationDestination(
            icon: Badge(isLabelVisible: live > 0, label: Text('$live'), child: icon(1, Icons.terminal_outlined, Icons.terminal_rounded)),
            selectedIcon: Badge(isLabelVisible: live > 0, label: Text('$live'), child: icon(1, Icons.terminal_outlined, Icons.terminal_rounded)),
            label: 'Sessions',
          ),
          NavigationDestination(icon: icon(2, Icons.code_outlined, Icons.data_object_rounded), selectedIcon: icon(2, Icons.code_outlined, Icons.data_object_rounded), label: 'Commands'),
          NavigationDestination(icon: icon(3, Icons.more_horiz_outlined, Icons.apps_rounded), selectedIcon: icon(3, Icons.more_horiz_outlined, Icons.apps_rounded), label: 'More'),
        ],
      ),
    );
  }
}

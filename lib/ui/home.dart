import 'package:flutter/material.dart';

import '../main.dart';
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

class _HomeShellState extends State<HomeShell> with SingleTickerProviderStateMixin {
  int tab = 0;

  /// Switching tabs fades the new one in and lifts it a little; the others keep their state.
  late final _fade = AnimationController(vsync: this, duration: Motion.slow, value: 1);

  void go(int t) {
    if (t == tab) return;
    setState(() => tab = t);
    _fade.forward(from: 0);
  }

  @override
  void dispose() {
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
          child: IndexedStack(index: tab, children: const [ServersPage(), SessionsPage(), SnippetsPage(), MorePage()]),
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

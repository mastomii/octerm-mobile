import 'package:flutter/material.dart';

import '../main.dart';
import '../ssh/session.dart';
import '../theme.dart';
import 'dialogs.dart';
import 'home.dart';
import 'terminal_page.dart';
import 'widgets.dart';

class SessionsPage extends StatelessWidget {
  const SessionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sessions'),
        actions: [
          IconButton(
            tooltip: 'New local terminal',
            icon: const Icon(Icons.add_to_home_screen_rounded),
            onPressed: () => openLocalTerminal(context),
          ),
          if (s.sessions.any((x) => !x.live && x.state != SessionState.connecting))
            TextButton(
              onPressed: () {
                for (final x in [...s.sessions]) {
                  if (!x.live && x.state != SessionState.connecting) s.closeSession(x);
                }
              },
              child: const Text('Clear closed'),
            ),
        ],
      ),
      body: s.sessions.isEmpty
          ? EmptyState(
              icon: Icons.terminal_rounded,
              title: 'No open sessions',
              body: 'Tap a server to open a terminal, or open a terminal on this phone. Sessions stay open while you switch between screens.',
              action: Wrap(spacing: 10, runSpacing: 8, alignment: WrapAlignment.center, children: [
                OutlinedButton(onPressed: () => HomeShell.goTo(context, 0), child: const Text('Go to servers')),
                FilledButton.icon(onPressed: () => openLocalTerminal(context), icon: const Icon(Icons.terminal_rounded, size: 18), label: const Text('Local terminal')),
              ]),
            )
          : ListView(
              padding: const EdgeInsets.only(top: 8, bottom: 24),
              children: [
                for (final (i, t) in s.sessions.indexed)
                  Tile(
                    index: i,
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TerminalPage(initial: t))),
                    child: Row(children: [
                      HostAvatar(t.host),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(t.host.displayLabel, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                          const SizedBox(height: 3),
                          Row(children: [
                            Dot(switch (t.state) {
                              SessionState.connected => p.green,
                              SessionState.connecting => p.amber,
                              SessionState.failed => p.red,
                              SessionState.closed => p.faint,
                            }, size: 7, pulse: t.state == SessionState.connected || t.state == SessionState.connecting),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                switch (t.state) {
                                  SessionState.connected => '${t.local ? 'Running' : 'Connected'} · ${ago(t.started)} · ${bytesText(t.bytes)}',
                                  SessionState.connecting => t.local ? 'Starting…' : 'Connecting…',
                                  SessionState.failed => t.error ?? 'Failed',
                                  SessionState.closed => 'Closed',
                                },
                                style: TextStyle(color: p.dim, fontSize: 13),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ]),
                        ]),
                      ),
                      IconButton(
                        icon: Icon(Icons.close_rounded, color: p.dim),
                        onPressed: () async {
                          if (t.live && !await confirm(context, title: 'Close this session?', body: t.local ? 'The shell and anything running in it stop.' : 'The connection to ${t.host.displayLabel} ends.', action: 'Close')) return;
                          s.closeSession(t);
                        },
                      ),
                    ]),
                  ),
              ],
            ),
    );
  }
}

/// Opens a new terminal on the phone's own shell.
void openLocalTerminal(BuildContext context) {
  final t = AppScope.read(context).openLocal();
  Navigator.push(context, MaterialPageRoute(builder: (_) => TerminalPage(initial: t)));
}

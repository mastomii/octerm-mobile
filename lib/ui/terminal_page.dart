import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:xterm/xterm.dart';

import '../main.dart';
import '../ssh/session.dart';
import '../theme.dart';
import 'dialogs.dart';
import 'sftp_page.dart';
import 'snippets_page.dart';
import 'widgets.dart';
import 'motion.dart';

class TerminalPage extends StatefulWidget {
  final TermSession initial;
  const TerminalPage({super.key, required this.initial});

  @override
  State<TerminalPage> createState() => _TerminalPageState();
}

class _TerminalPageState extends State<TerminalPage> {
  late TermSession cur = widget.initial;
  final focus = FocusNode();
  final controller = TerminalController();

  @override
  void initState() {
    super.initState();
    final s = AppScope.read(context);
    if (s.settings.keepScreenOn) WakelockPlus.enable();
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    focus.dispose();
    controller.dispose();
    super.dispose();
  }

  bool _leaving = false;

  void _switch(TermSession t) {
    if (cur == t) return;
    controller.clearSelection();
    cur = t;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    if (!s.sessions.contains(cur)) {
      if (s.sessions.isEmpty) {
        // Leave once. This build runs again for every change while the page is going away, and a
        // second pop would take the home page with it and leave a black screen.
        if (!_leaving) {
          _leaving = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            final route = ModalRoute.of(context);
            if (route == null || !route.isActive || route.isFirst) return;
            route.isCurrent ? Navigator.of(context).pop() : Navigator.of(context).removeRoute(route);
          });
        }
        return Scaffold(backgroundColor: Pal.of(context).window);
      }
      _switch(s.sessions.last);
    }
    final scheme = schemeFor(cur.host.colorScheme.isNotEmpty ? cur.host.colorScheme : s.settings.scheme, Theme.of(context).brightness);
    final bg = Color(0xFF000000 | scheme.bg);
    final (statusText, statusColor) = switch (cur.state) {
      SessionState.connecting => (cur.local ? 'Starting' : 'Connecting', p.amber),
      SessionState.connected => (cur.local ? 'Running' : 'Connected', p.green),
      SessionState.closed => ('Closed', p.faint),
      SessionState.failed => ('Failed', p.red),
    };

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: p.window,
        titleSpacing: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(cur.host.displayLabel, style: const TextStyle(fontFamily: 'SpaceGrotesk', fontSize: 17, fontWeight: FontWeight.w600)),
          Row(children: [
            Dot(statusColor, size: 7, pulse: cur.state == SessionState.connecting),
            const SizedBox(width: 5),
            Flexible(child: Text('$statusText  ·  ${cur.local ? 'this phone' : cur.host.endpoint}', style: TextStyle(fontFamily: 'Inter', fontSize: 12, color: p.dim), overflow: TextOverflow.ellipsis)),
            if (!cur.local && cur.host.os.isNotEmpty) ...[const SizedBox(width: 6), OsPill(cur.host.os)],
          ]),
        ]),
        actions: [
          IconButton(tooltip: 'Run a command', icon: const Icon(Icons.code_rounded), onPressed: cur.live ? () => _runSnippet(context) : null),
          PopupMenuButton<String>(
            onSelected: (v) => _menu(context, v),
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'paste', child: ListTile(leading: Icon(Icons.content_paste_rounded), title: Text('Paste'), dense: true)),
              const PopupMenuItem(value: 'copy', child: ListTile(leading: Icon(Icons.copy_rounded), title: Text('Copy selection'), dense: true)),
              if (!cur.local) ...const [
                PopupMenuItem(value: 'sftp', child: ListTile(leading: Icon(Icons.compare_arrows_rounded), title: Text('SFTP'), dense: true)),
                PopupMenuItem(value: 'files', child: ListTile(leading: Icon(Icons.folder_open_rounded), title: Text('File manager'), dense: true)),
              ],
              const PopupMenuItem(value: 'bigger', child: ListTile(leading: Icon(Icons.text_increase_rounded), title: Text('Larger text'), dense: true)),
              const PopupMenuItem(value: 'smaller', child: ListTile(leading: Icon(Icons.text_decrease_rounded), title: Text('Smaller text'), dense: true)),
              if (!cur.live && cur.state != SessionState.connecting)
                PopupMenuItem(value: 'reconnect', child: ListTile(leading: const Icon(Icons.refresh_rounded), title: Text(cur.local ? 'Restart shell' : 'Reconnect'), dense: true)),
              if (cur.live) PopupMenuItem(value: 'disconnect', child: ListTile(leading: Icon(cur.local ? Icons.stop_circle_outlined : Icons.link_off_rounded), title: Text(cur.local ? 'Stop shell' : 'Disconnect'), dense: true)),
              const PopupMenuItem(value: 'close', child: ListTile(leading: Icon(Icons.close_rounded), title: Text('Close session'), dense: true)),
            ],
          ),
        ],
        bottom: s.sessions.length > 1
            ? PreferredSize(
                preferredSize: const Size.fromHeight(44),
                child: SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                    children: [
                      for (final t in s.sessions)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            showCheckmark: false,
                            selected: t == cur,
                            onSelected: (_) => setState(() => _switch(t)),
                            avatar: Dot(t.live ? p.green : (t.state == SessionState.connecting ? p.amber : p.faint), size: 7),
                            label: Text(t.host.displayLabel),
                          ),
                        ),
                    ],
                  ),
                ),
              )
            : null,
      ),
      body: SafeArea(
        top: false,
        child: Column(children: [
          Expanded(
            child: GestureDetector(
              onTap: () => focus.requestFocus(),
              child: TerminalView(
                cur.terminal,
                key: ValueKey(cur.id),
                controller: controller,
                focusNode: focus,
                autofocus: true,
                theme: scheme.theme,
                textStyle: TerminalStyle(fontSize: s.settings.fontSize, fontFamily: 'CascadiaMono', height: 1.2),
                padding: const EdgeInsets.fromLTRB(6, 6, 6, 2),
                keyboardType: TextInputType.visiblePassword,
                keyboardAppearance: Theme.of(context).brightness,
                deleteDetection: true,
              ),
            ),
          ),
          if (cur.state == SessionState.failed || cur.state == SessionState.closed)
            Container(
              color: p.elevated,
              padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
              child: Row(children: [
                Icon(cur.state == SessionState.failed ? Icons.error_outline_rounded : Icons.link_off_rounded, color: cur.state == SessionState.failed ? p.red : p.dim, size: 20),
                const SizedBox(width: 10),
                Expanded(child: Text(cur.error ?? (cur.local ? 'The shell has ended.' : 'The connection ended.'), style: TextStyle(color: p.text, fontSize: 13))),
                TextButton(onPressed: () => cur.connect(), child: Text(cur.local ? 'Restart' : 'Reconnect')),
              ]),
            ),
          if (s.settings.extraKeys) _ExtraKeys(session: cur, onKey: () => focus.requestFocus()),
        ]),
      ),
    );
  }

  Future<void> _menu(BuildContext context, String v) async {
    final s = AppScope.read(context);
    switch (v) {
      case 'paste':
        final d = await Clipboard.getData('text/plain');
        if (d?.text != null) cur.paste(d!.text!);
      case 'copy':
        final sel = controller.selection;
        if (sel == null) {
          toast(context, 'Long-press the terminal to select text first.');
        } else {
          final text = cur.terminal.buffer.getText(sel);
          controller.clearSelection();
          if (context.mounted) await copyText(context, text);
        }
      case 'sftp':
        openSftp(context, s.db.host(cur.host.id) ?? cur.host);
      case 'files':
        openFiles(context, s.db.host(cur.host.id) ?? cur.host);
      case 'bigger':
        s.settings.fontSize = (s.settings.fontSize + 1).clamp(8, 28);
        s.changed();
      case 'smaller':
        s.settings.fontSize = (s.settings.fontSize - 1).clamp(8, 28);
        s.changed();
      case 'reconnect':
        cur.connect();
      case 'disconnect':
        cur.disconnect();
      case 'close':
        if (cur.live && !await confirm(context, title: 'Close this session?', body: cur.local ? 'The shell and anything running in it stop.' : 'The connection to ${cur.host.displayLabel} ends.', action: 'Close')) return;
        s.closeSession(cur);
    }
  }

  Future<void> _runSnippet(BuildContext context) async {
    final text = await pickAndRenderSnippet(context);
    if (text != null) {
      cur.send(text.endsWith('\n') ? text.replaceAll('\n', '\r') : '$text\r');
      focus.requestFocus();
    }
  }
}

/// The keys a phone keyboard lacks. Ctrl and Alt stay down for the next key.
class _ExtraKeys extends StatelessWidget {
  final TermSession session;
  final VoidCallback onKey;
  const _ExtraKeys({required this.session, required this.onKey});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    Widget key(String label, VoidCallback onTap, {bool on = false, IconData? icon, bool repeat = false}) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2.5),
        child: AnimatedContainer(
          duration: Motion.fast,
          decoration: BoxDecoration(color: on ? p.accent : p.control, borderRadius: BorderRadius.circular(8)),
          child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
              onKey();
            },
            child: Container(
              constraints: const BoxConstraints(minWidth: 42),
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: on ? p.accent : p.border)),
              child: icon != null
                  ? SwapIcon(icon, size: 18, color: on ? p.onAccent : p.text)
                  : Text(label, style: TextStyle(fontFamily: 'CascadiaMono', fontSize: 13.5, color: on ? p.onAccent : p.text, fontWeight: FontWeight.w600)),
            ),
          ),
        ),
        ),
      );
    }

    void ch(String c) => session.terminal.textInput(c);
    return Container(
      color: p.window,
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: SizedBox(
        height: 38,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          children: [
            key('Esc', () => session.key(TerminalKey.escape)),
            key('Tab', () => session.key(TerminalKey.tab)),
            key('Ctrl', session.toggleCtrl, on: session.ctrl),
            key('Alt', session.toggleAlt, on: session.alt),
            key('', () => session.key(TerminalKey.arrowLeft), icon: Icons.arrow_back_rounded),
            key('', () => session.key(TerminalKey.arrowUp), icon: Icons.arrow_upward_rounded),
            key('', () => session.key(TerminalKey.arrowDown), icon: Icons.arrow_downward_rounded),
            key('', () => session.key(TerminalKey.arrowRight), icon: Icons.arrow_forward_rounded),
            key('/', () => ch('/')),
            key('-', () => ch('-')),
            key('|', () => ch('|')),
            key('~', () => ch('~')),
            key('Home', () => session.key(TerminalKey.home)),
            key('End', () => session.key(TerminalKey.end)),
            key('PgUp', () => session.key(TerminalKey.pageUp)),
            key('PgDn', () => session.key(TerminalKey.pageDown)),
            key('^C', () => session.send('\x03')),
            key('^D', () => session.send('\x04')),
            key('^Z', () => session.send('\x1a')),
            key('^L', () => session.send('\x0c')),
          ],
        ),
      ),
    );
  }
}

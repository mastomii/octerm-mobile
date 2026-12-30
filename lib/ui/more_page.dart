import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../lock.dart';
import '../main.dart';
import '../model.dart';
import '../ssh/session.dart';
import '../theme.dart';
import '../version.dart';
import 'dialogs.dart';
import 'host_form.dart';
import 'servers_page.dart' show quickConnect;
import 'lock_screen.dart';
import 'sessions_page.dart';
import 'keys_page.dart';
import 'sync_page.dart';
import 'widgets.dart';
import 'brand.dart';

class MorePage extends StatelessWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final lock = LockScope.of(context);
    final p = Pal.of(context);
    var n = 0; // rows ease in one after another
    Widget row(IconData icon, Color color, String title, String sub, Widget page, {int? count, String? route}) => Tile(
      index: n++,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => page,
          settings: RouteSettings(name: route),
        ),
      ),
      child: Row(
        children: [
          IconBox(icon, color: color, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                Text(sub, style: TextStyle(color: p.dim, fontSize: 12.5)),
              ],
            ),
          ),
          if (count != null) Text('$count', style: TextStyle(color: p.dim)),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right_rounded, color: p.faint),
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const SectionLabel('Workspace'),
          row(Icons.key_rounded, p.amber, 'Keys', 'SSH keys for logging in', const KeysPage(), count: s.db.keys.length),
          row(Icons.swap_horiz_rounded, p.blue, 'Tunnels', 'Port forwards (from your computer)', const TunnelsPage(), count: s.db.portForwards.length),
          row(Icons.verified_user_rounded, p.green, 'Fingerprints', 'Server keys you trust', const KnownHostsPage(), count: trustedKeys(s.db.knownHosts).length),
          const SectionLabel('Activity'),
          row(Icons.history_rounded, const Color(0xFFC98BF0), 'History', 'Past sessions', const HistoryPage(), count: s.db.logs.length),
          const SectionLabel('This phone'),
          Tile(
            index: n++,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            onTap: () => openLocalTerminal(context),
            child: Row(
              children: [
                IconBox(Icons.terminal_rounded, color: p.green, size: 38),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Local terminal', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                      Text('A shell on this phone, with its own home folder', style: TextStyle(color: p.dim, fontSize: 12.5)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: p.faint),
              ],
            ),
          ),
          const SectionLabel('App'),
          row(
            s.syncError.isNotEmpty ? Icons.sync_problem_rounded : Icons.sync_rounded,
            s.syncError.isNotEmpty ? p.red : p.green,
            'Sync',
            s.sync == null
                ? 'Same servers as Octerm on your computer'
                : (s.syncError.isNotEmpty ? 'Sync failed — tap for details' : (s.sync!.lastOk > 0 ? 'On · synced ${ago(s.sync!.lastOk)}' : 'On')),
            const SyncPage(),
            route: 'sync',
          ),
          row(lock.mode == LockMode.biometric ? Icons.fingerprint_rounded : (lock.enabled ? Icons.lock_rounded : Icons.lock_open_rounded), p.amber, 'App lock', switch (lock.mode) {
            LockMode.off => 'Off',
            LockMode.pin => 'On · PIN',
            LockMode.biometric => 'On · fingerprint',
          }, const LockSettingsPage()),
          row(Icons.tune_rounded, p.accent, 'Settings', 'Theme, terminal, defaults', const SettingsPage()),
          row(Icons.import_export_rounded, p.blue, 'Import & export', 'Bring servers over from Octerm on your computer', const BackupPage()),
          if (Platform.isAndroid) ...[
            const SizedBox(height: 8),
            Tile(
              index: n++,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              onTap: () async {
                final open = s.sessions.where((x) => x.live || x.state == SessionState.connecting).length;
                final ok = await confirm(
                  context,
                  title: 'Quit Octerm?',
                  body: open == 0
                      ? 'Octerm closes completely.'
                      : '$open open session${open == 1 ? '' : 's'} will be closed. Swiping Octerm out of recent apps keeps sessions running; quitting does not.',
                  action: 'Quit',
                );
                if (ok) await s.quit();
              },
              child: Row(
                children: [
                  IconBox(Icons.power_settings_new_rounded, color: p.red, size: 38),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Quit Octerm', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                        Text('Close all sessions and the app', style: TextStyle(color: p.dim, fontSize: 12.5)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 24),
          Center(
            child: Column(
              children: [
                const OctermMark(size: 40, alive: true),
                const SizedBox(height: 8),
                Text('Octerm Mobile $appVersion', style: TextStyle(color: p.dim, fontSize: 12.5)),
                Text(s.sync == null ? 'Your data stays on this phone, encrypted.' : 'Encrypted on this phone before it syncs.', style: TextStyle(color: p.faint, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// --- settings --------------------------------------------------------------------------------

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final st = s.settings;
    final preview = schemeFor(st.scheme, Theme.of(context).brightness);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const SectionLabel('Appearance'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'dark', label: Text('Dark'), icon: Icon(Icons.dark_mode_rounded)),
                ButtonSegment(value: 'light', label: Text('Light'), icon: Icon(Icons.light_mode_rounded)),
                ButtonSegment(value: 'system', label: Text('System'), icon: Icon(Icons.brightness_auto_rounded)),
              ],
              selected: {st.theme},
              onSelectionChanged: (v) {
                st.theme = v.first;
                s.changed();
              },
            ),
          ),
          const SectionLabel('Terminal'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: schemeNames.contains(st.scheme) ? st.scheme : 'Octerm',
              decoration: const InputDecoration(labelText: 'Colour scheme'),
              items: [for (final n in schemeNames) DropdownMenuItem(value: n, child: Text(n == 'Octerm' ? 'Octerm (follows theme)' : n))],
              onChanged: (v) {
                st.scheme = v ?? 'Octerm';
                s.changed();
              },
            ),
          ),
          Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Color(0xFF000000 | preview.bg),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: p.border),
            ),
            child: Text.rich(
              TextSpan(
                style: TextStyle(fontFamily: 'CascadiaMono', fontSize: st.fontSize, color: Color(0xFF000000 | preview.fg), height: 1.3),
                children: [
                  TextSpan(
                    text: 'deploy@web-01',
                    style: TextStyle(color: Color(0xFF000000 | preview.ansi[2])),
                  ),
                  const TextSpan(text: ':'),
                  TextSpan(
                    text: '~/app',
                    style: TextStyle(color: Color(0xFF000000 | preview.ansi[4])),
                  ),
                  const TextSpan(text: '\$ ls\n'),
                  TextSpan(
                    text: 'releases  ',
                    style: TextStyle(color: Color(0xFF000000 | preview.ansi[4])),
                  ),
                  TextSpan(
                    text: 'deploy.sh  ',
                    style: TextStyle(color: Color(0xFF000000 | preview.ansi[2])),
                  ),
                  const TextSpan(text: 'README.md\n'),
                  TextSpan(
                    text: 'ERROR ',
                    style: TextStyle(color: Color(0xFF000000 | preview.ansi[1])),
                  ),
                  TextSpan(
                    text: 'WARN ',
                    style: TextStyle(color: Color(0xFF000000 | preview.ansi[3])),
                  ),
                  const TextSpan(text: 'done in 41s'),
                ],
              ),
            ),
          ),
          ListTile(
            title: const Text('Text size'),
            subtitle: Slider(
              value: st.fontSize.clamp(8, 28),
              min: 8,
              max: 28,
              divisions: 20,
              label: st.fontSize.toStringAsFixed(0),
              onChanged: (v) {
                st.fontSize = v;
                s.changed();
              },
            ),
            trailing: Text(st.fontSize.toStringAsFixed(0)),
          ),
          SwitchListTile(
            value: st.extraKeys,
            onChanged: (v) {
              st.extraKeys = v;
              s.changed();
            },
            title: const Text('Extra keys bar'),
            subtitle: const Text('Esc, Tab, Ctrl, Alt, arrows above the keyboard'),
          ),
          SwitchListTile(
            value: st.keepScreenOn,
            onChanged: (v) {
              st.keepScreenOn = v;
              s.changed();
            },
            title: const Text('Keep screen on'),
            subtitle: const Text('While a terminal is open'),
          ),
          const SectionLabel('Defaults for new servers'),
          _TextSetting(label: 'Username', value: st.defaultUsername, onSave: (v) => st.defaultUsername = v.trim()),
          _TextSetting(label: 'Port', value: '${st.defaultPort}', isPort: true, onSave: (v) => st.defaultPort = int.tryParse(v.trim()) ?? 22),
        ],
      ),
    );
  }
}

class _TextSetting extends StatelessWidget {
  final String label, value;
  final bool isPort;
  final void Function(String) onSave;
  const _TextSetting({required this.label, required this.value, required this.onSave, this.isPort = false});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return ListTile(
      title: Text(label),
      trailing: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.5),
        child: Text(value.isEmpty ? 'Not set' : value, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.dim)),
      ),
      onTap: () async {
        final v = await promptText(context, title: label, initial: value, keyboard: isPort ? TextInputType.number : null);
        if (v != null && context.mounted) {
          if (isPort && v.trim().isNotEmpty && !validPort(v)) return toast(context, 'Enter a port from 1 to 65535.');
          onSave(v);
          AppScope.read(context).changed();
        }
      },
    );
  }
}

// --- import / export -------------------------------------------------------------------------

class BackupPage extends StatelessWidget {
  const BackupPage({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Import & export')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'On your computer, open Octerm → Settings → Backup → Export (turn on “Include secrets” to bring passwords and keys too). Send the file to this phone, then import it here. Items with the same ID are updated, the rest are added.',
            style: TextStyle(color: p.dim, height: 1.45),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(onPressed: () => _importFile(context), icon: const Icon(Icons.file_open_rounded), label: const Text('Import backup file')),
          const SizedBox(height: 10),
          OutlinedButton.icon(onPressed: () => _importText(context), icon: const Icon(Icons.content_paste_rounded), label: const Text('Paste backup JSON')),
          const SizedBox(height: 28),
          const Divider(),
          const SizedBox(height: 20),
          Text('Export everything from this phone in the same format the desktop reads.', style: TextStyle(color: p.dim, height: 1.45)),
          const SizedBox(height: 12),
          OutlinedButton.icon(onPressed: () => _export(context, secrets: false), icon: const Icon(Icons.save_alt_rounded), label: const Text('Export (without secrets)')),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _export(context, secrets: true),
            icon: Icon(Icons.warning_amber_rounded, color: p.amber),
            label: const Text('Export with passwords & keys'),
          ),
        ],
      ),
    );
  }

  Future<void> _importFile(BuildContext context) async {
    final f = await FilePicker.pickFile(dialogTitle: 'Octerm backup');
    if (f == null) return;
    final text = utf8.decode(await f.xFile.readAsBytes(), allowMalformed: true);
    if (context.mounted) _apply(context, text);
  }

  Future<void> _importText(BuildContext context) async {
    final t = await promptText(context, title: 'Paste backup', label: 'The JSON from an Octerm export', action: 'Import', maxLines: 8);
    if (t != null && context.mounted) _apply(context, t);
  }

  Future<void> _apply(BuildContext context, String text) async {
    final s = AppScope.read(context);
    final Db other;
    try {
      final j = jsonDecode(text);
      if (j is! Map) throw const FormatException();
      other = Db.fromJson(Map<String, dynamic>.from(j));
    } catch (_) {
      return toast(context, 'That is not an Octerm backup.');
    }
    final total = other.hosts.length + other.groups.length + other.keys.length + other.knownHosts.length + other.snippets.length + other.portForwards.length;
    if (total == 0) return toast(context, 'No items to import from this backup.');
    // Items with an ID that is already here are replaced by the file's version: say so first.
    var clearsSecrets = false;
    int overlap<T extends Object>(List<T> mine, List<T> theirs, String Function(T) id, [bool Function(T, T)? clears]) {
      final existing = {for (final m in mine) id(m): m};
      var count = 0;
      for (final item in theirs) {
        final old = existing[id(item)];
        if (old == null) continue;
        if (clears?.call(old, item) == true) clearsSecrets = true;
        count++;
      }
      return count;
    }

    final replaced =
        overlap(s.db.hosts, other.hosts, (x) => x.id, (a, b) => a.password.isNotEmpty && b.password.isEmpty) +
        overlap(s.db.groups, other.groups, (x) => x.id, (a, b) => a.password.isNotEmpty && b.password.isEmpty) +
        overlap(s.db.keys, other.keys, (x) => x.id, (a, b) => (a.private.isNotEmpty && b.private.isEmpty) || (a.passphrase.isNotEmpty && b.passphrase.isEmpty)) +
        overlap(s.db.knownHosts, other.knownHosts, (x) => x.id) +
        overlap(s.db.snippets, other.snippets, (x) => x.id) +
        overlap(s.db.portForwards, other.portForwards, (x) => x.id);
    if (replaced > 0 &&
        !await confirm(
          context,
          title: 'Replace $replaced item${replaced == 1 ? '' : 's'}?',
          body: 'The backup will replace $replaced existing item${replaced == 1 ? '' : 's'} and add ${total - replaced}.'
              '${clearsSecrets ? '\n\nThis will erase saved passwords, private keys or passphrases missing from the backup.' : ''}',
          action: clearsSecrets ? 'Replace anyway' : 'Import',
        )) {
      return;
    }
    final r = s.importDb(other);
    if (context.mounted) toast(context, 'Imported: ${r.added} added, ${r.updated} updated');
  }

  Future<void> _export(BuildContext context, {required bool secrets}) async {
    final s = AppScope.read(context);
    if (secrets &&
        !await confirm(
          context,
          title: 'Export with secrets?',
          body: 'Passwords and private keys are written in plain text. Keep the file somewhere safe and delete it after use.',
          action: 'Export',
          danger: false,
        )) {
      return;
    }
    final j = s.db.toJson();
    j.remove('mobile_settings');
    j.remove('logs');
    if (!secrets) {
      for (final h in j['hosts'] as List) {
        h['password'] = '';
      }
      for (final g in j['groups'] as List) {
        g['password'] = '';
      }
      for (final k in j['keys'] as List) {
        k['private'] = '';
        k['passphrase'] = '';
      }
    }
    final bytes = Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent('  ').convert(j)));
    final d = DateTime.now();
    final name = 'octerm-mobile-${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}.json';
    final uri = await FilePicker.saveFile(fileName: name, bytes: bytes, mimeType: 'application/json');
    if (uri != null && context.mounted) toast(context, 'Saved $name');
  }
}

// --- known hosts -----------------------------------------------------------------------------

/// Trusted keys with copies folded together, oldest first in each group. Two devices that trusted
/// the same server before they synced each keep their own entry; the list shows it once.
List<List<KnownHost>> trustedKeys(List<KnownHost> all) {
  final groups = <String, List<KnownHost>>{};
  for (final k in all) {
    groups.putIfAbsent('${k.host.toLowerCase()}|${k.port}|${k.keyType}|${k.fingerprint}', () => []).add(k);
  }
  return [for (final g in groups.values) g..sort((a, b) => a.added.compareTo(b.added))];
}

class KnownHostsPage extends StatefulWidget {
  const KnownHostsPage({super.key});
  @override
  State<KnownHostsPage> createState() => _KnownHostsPageState();
}

class _KnownHostsPageState extends State<KnownHostsPage> {
  final query = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppScope.of(context).db.knownHosts.isEmpty && query.text.isNotEmpty) query.clear();
  }

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final ql = query.text.trim().toLowerCase();
    final list = trustedKeys(s.db.knownHosts).where((g) => ql.isEmpty || g.first.host.toLowerCase().contains(ql) || g.first.fingerprint.toLowerCase().contains(ql)).toList()
      ..sort((a, b) => a.first.host.compareTo(b.first.host));
    return Scaffold(
      appBar: AppBar(title: const Text('Fingerprints')),
      body: s.db.knownHosts.isEmpty
          ? EmptyState(
              icon: Icons.verified_user_rounded,
              title: 'No trusted servers yet',
              action: FilledButton(onPressed: () => quickConnect(context), child: const Text('Quick connect')),
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                SearchField(controller: query, hint: 'Search fingerprints', onChanged: (_) => setState(() {})),
                const SizedBox(height: 8),
                if (list.isEmpty) NoMatches('No matching fingerprints', onClear: () => setState(query.clear)),
                for (final (i, g) in list.indexed)
                  for (final k in [g.first])
                    Tile(
                      index: i,
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(k.port == 22 ? k.host : '${k.host}:${k.port}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                                const SizedBox(height: 2),
                                Text('${k.keyType}  ·  added ${ago(k.added)}', style: TextStyle(color: p.dim, fontSize: 12.5)),
                                const SizedBox(height: 4),
                                Text(
                                  k.fingerprint,
                                  style: TextStyle(fontFamily: 'CascadiaMono', fontSize: 11.5, color: p.faint),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Forget fingerprint for ${k.host}',
                            icon: Icon(Icons.delete_outline_rounded, color: p.dim),
                            onPressed: () async {
                              if (await confirm(context, title: 'Forget this key?', body: 'You will be asked to trust ${k.host} again next time.', action: 'Forget')) {
                                for (final x in g) {
                                  s.deleteKnown(x.id);
                                }
                              }
                            },
                          ),
                        ],
                      ),
                    ),
              ],
            ),
    );
  }
}

// --- history ---------------------------------------------------------------------------------

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    String dur(int ms) {
      final d = Duration(milliseconds: ms);
      if (d.inHours > 0) return '${d.inHours} h ${d.inMinutes % 60} min';
      if (d.inMinutes > 0) return '${d.inMinutes} min';
      return '${d.inSeconds} s';
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        actions: [
          if (s.db.logs.isNotEmpty)
            TextButton(
              onPressed: () async {
                if (await confirm(context, title: 'Clear history?', action: 'Clear')) {
                  s.db.logs.clear();
                  s.changed();
                }
              },
              child: const Text('Clear'),
            ),
        ],
      ),
      body: s.db.logs.isEmpty
          ? EmptyState(
              icon: Icons.history_rounded,
              title: 'No closed sessions',
              action: FilledButton(onPressed: () => quickConnect(context), child: const Text('Quick connect')),
            )
          : ListView(
              padding: const EdgeInsets.only(top: 8, bottom: 24),
              children: [
                for (final l in s.db.logs)
                  ListTile(
                    leading: Icon(Icons.terminal_rounded, color: p.dim),
                    title: Text(l.hostLabel),
                    subtitle: Text('${ago(l.started)}  ·  ${dur(l.ended - l.started)}  ·  ${bytesText(l.bytes)}', style: TextStyle(color: p.dim)),
                    onTap: () {
                      final h = s.db.host(l.hostId);
                      if (h == null) toast(context, 'That server was deleted.');
                    },
                  ),
              ],
            ),
    );
  }
}

// --- tunnels ---------------------------------------------------------------------------------

/// Port forwards are kept (and editable) so they travel with the desktop's data; they run on
/// the computer, not on the phone.
class TunnelsPage extends StatelessWidget {
  const TunnelsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    void addTunnel() => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TunnelForm(pf: PortForward(id: newId('pf'), hostId: s.db.hosts.first.id))),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Tunnels')),
      floatingActionButton: s.db.hosts.isEmpty || s.db.portForwards.isEmpty
          ? null
          : FloatingActionButton(
              heroTag: null,
              backgroundColor: p.accent,
              foregroundColor: p.onAccent,
              tooltip: 'New tunnel',
              onPressed: addTunnel,
              child: const Icon(Icons.add_rounded),
            ),
      body: s.db.portForwards.isEmpty
          ? EmptyState(
              icon: Icons.swap_horiz_rounded,
              title: s.db.hosts.isEmpty ? 'Tunnels need a server' : 'No tunnels',
              action: s.db.hosts.isEmpty
                  ? FilledButton(onPressed: () => openHostForm(context), child: const Text('New server'))
                  : FilledButton(onPressed: addTunnel, child: const Text('New tunnel')),
            )
          : ListView(
              padding: const EdgeInsets.only(top: 8, bottom: 96),
              children: [
                for (final (i, t) in s.db.portForwards.indexed)
                  Tile(
                    index: i,
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TunnelForm(pf: t))),
                    child: Row(
                      children: [
                        IconBox(Icons.swap_horiz_rounded, color: p.blue, size: 38),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(t.label.isEmpty ? t.summary : t.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                              Text('${t.pfType}  ·  ${s.db.host(t.hostId)?.displayLabel ?? 'no server'}', style: TextStyle(color: p.dim, fontSize: 12.5)),
                              Text(
                                t.summary,
                                style: TextStyle(fontFamily: 'CascadiaMono', fontSize: 11.5, color: p.faint),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class TunnelForm extends StatefulWidget {
  final PortForward pf;
  const TunnelForm({super.key, required this.pf});
  @override
  State<TunnelForm> createState() => _TunnelFormState();
}

class _TunnelFormState extends State<TunnelForm> {
  late final PortForward t = PortForward.fromJson(widget.pf.toJson());
  late final label = TextEditingController(text: t.label);
  late final bindA = TextEditingController(text: t.bindAddress);
  late final bindP = TextEditingController(text: '${t.bindPort}');
  late final destA = TextEditingController(text: t.destAddress);
  late final destP = TextEditingController(text: '${t.destPort}');
  late final String _initial = _snapshot();

  @override
  void initState() {
    super.initState();
    _initial;
  }

  void _fill(PortForward x) => x
    ..label = label.text.trim()
    ..bindAddress = bindA.text.trim()
    ..bindPort = int.tryParse(bindP.text) ?? x.bindPort
    ..destAddress = destA.text.trim()
    ..destPort = validPort(destP.text) ? int.parse(destP.text) : x.destPort;

  String _snapshot() {
    final x = PortForward.fromJson(t.toJson());
    _fill(x);
    return jsonEncode(x.toJson());
  }

  bool get _dirty => _snapshot() != _initial;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final exists = s.db.portForwards.any((x) => x.id == t.id);
    return UnsavedGuard(
      dirty: () => _dirty,
      child: Scaffold(
        appBar: AppBar(
          title: Text(exists ? 'Edit tunnel' : 'New tunnel'),
          actions: [
            if (exists)
              IconButton(
                tooltip: 'Delete tunnel',
                icon: Icon(Icons.delete_outline_rounded, color: p.red),
                onPressed: () async {
                  if (await confirm(context, title: 'Delete this tunnel?')) {
                    s.deletePortForward(t.id);
                    if (context.mounted) Navigator.pop(context);
                  }
                },
              ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton(
              onPressed: () async {
                if (!validPort(bindP.text, allowZero: true)) return toast(context, 'Enter a bind port from 0 to 65535.');
                if (t.pfType != 'Dynamic' && !validPort(destP.text)) return toast(context, 'Enter a destination port from 1 to 65535.');
                if (exists && _dirty && !await confirmSave(context, 'tunnel “${widget.pf.label.isEmpty ? widget.pf.summary : widget.pf.label}”')) return;
                if (!context.mounted) return;
                _fill(t);
                s.savePortForward(t);
                Navigator.pop(context);
              },
              child: const Text('Save'),
            ),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: label,
              decoration: const InputDecoration(labelText: 'Label'),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: s.db.host(t.hostId) == null ? null : t.hostId,
              decoration: const InputDecoration(labelText: 'Server'),
              items: [for (final h in s.db.hosts) DropdownMenuItem(value: h.id, child: Text(h.displayLabel, overflow: TextOverflow.ellipsis))],
              onChanged: (v) => setState(() => t.hostId = v ?? ''),
            ),
            const SizedBox(height: 14),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'Local', label: Text('Local')),
                ButtonSegment(value: 'Remote', label: Text('Remote')),
                ButtonSegment(value: 'Dynamic', label: Text('SOCKS')),
              ],
              selected: {t.pfType},
              onSelectionChanged: (v) => setState(() => t.pfType = v.first),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: bindA,
                    decoration: const InputDecoration(labelText: 'Bind address'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: bindP,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Port'),
                  ),
                ),
              ],
            ),
            if (t.pfType != 'Dynamic') ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: destA,
                      decoration: const InputDecoration(labelText: 'Destination'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: destP,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Port'),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            Text('Tunnels run in Octerm on your computer. They are kept here so your setup stays in one place.', style: TextStyle(color: p.dim, fontSize: 13, height: 1.4)),
          ],
        ),
      ),
    );
  }
}

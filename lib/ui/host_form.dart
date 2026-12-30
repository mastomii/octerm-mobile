import 'dart:convert';

import 'package:flutter/material.dart';

import '../main.dart';
import '../model.dart';
import '../theme.dart';
import 'dialogs.dart';
import 'widgets.dart';
import 'servers_page.dart' show connect;
import 'motion.dart';

Future<void> openHostForm(BuildContext context, {Host? host, String? groupId}) {
  return Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => HostForm(host: host, groupId: groupId),
    ),
  );
}

/// Server form with the desktop's three tabs: General, Login, Advanced.
class HostForm extends StatefulWidget {
  final Host? host;
  final String? groupId;
  const HostForm({super.key, this.host, this.groupId});

  @override
  State<HostForm> createState() => _HostFormState();
}

class _HostFormState extends State<HostForm> with SingleTickerProviderStateMixin {
  late final Host h = widget.host?.copy() ?? (Host.blank()..group = widget.groupId);
  late final bool isNew = widget.host == null;
  late final label = TextEditingController(text: h.label);
  late final address = TextEditingController(text: h.address);
  late final port = TextEditingController(text: h.port == 0 ? '' : '${h.port}');
  late final user = TextEditingController(text: h.username);
  late final pass = TextEditingController(text: h.password);
  final tagKey = GlobalKey<TagInputState>();
  late final tab = TabController(length: 3, vsync: this)..addListener(_onTab);

  /// A new server walks through every tab once (Next) before it can be saved.
  late final visited = <int>{
    0,
    if (!isNew) ...[1, 2],
  };
  late final startup = TextEditingController(text: h.startupCommand);
  late final keepalive = TextEditingController(text: '${h.keepalive}');
  late final notes = TextEditingController(text: h.notes);
  late final env = TextEditingController(text: h.env.map((p) => '${p[0]}=${p[1]}').join('\n'));
  bool hidePass = true;

  static const tabNames = ['General', 'Login', 'Advanced'];

  void _onTab() {
    if (visited.add(tab.index) || !tab.indexIsChanging) setState(() {});
  }

  @override
  void dispose() {
    tab.dispose();
    super.dispose();
  }

  /// The next tab not seen yet, or null when every tab has been seen.
  int? get _nextTab {
    for (var i = 1; i <= 3; i++) {
      final t = (tab.index + i) % 3;
      if (!visited.contains(t)) return t;
    }
    return null;
  }

  void _next(int to) {
    if (tab.index == 0 && !_validateGeneral()) return;
    FocusScope.of(context).unfocus();
    tab.animateTo(to);
  }

  /// The form as saved now, to tell whether anything changed.
  late final String _initial = _snapshot();

  @override
  void initState() {
    super.initState();
    _initial;
  }

  String _snapshot() => jsonEncode((h.copy().._fill(this, commitTags: false)).toJson());

  bool get _dirty => _snapshot() != _initial;

  bool _validateGeneral() {
    if (address.text.trim().isEmpty) {
      toast(context, 'Enter the server address.');
      tab.animateTo(0);
      return false;
    }
    if (port.text.trim().isNotEmpty && !validPort(port.text, allowZero: true)) {
      toast(context, 'Enter a port from 1 to 65535 or leave it blank.');
      tab.animateTo(0);
      return false;
    }
    return true;
  }

  Future<void> _save({bool andConnect = false}) async {
    if (!_validateGeneral()) return;
    if (!isNew && _dirty && !await confirmSave(context, 'server “${widget.host!.displayLabel}”')) return;
    if (!mounted) return;
    h._fill(this);
    final s = AppScope.read(context);
    s.saveHost(h);
    Navigator.pop(context);
    if (andConnect) connect(context, h);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final db = s.db;
    final inherited = db.effective(Host(id: '', group: h.group, port: 0));
    final hostChoices = db.hosts.where((x) => x.id != h.id).toList()..sort((a, b) => a.displayLabel.compareTo(b.displayLabel));
    final next = _nextTab;
    return UnsavedGuard(
      dirty: () => _dirty,
      child: Scaffold(
      appBar: AppBar(
        title: Text(isNew ? 'New server' : 'Edit server'),
        bottom: TabBar(
          controller: tab,
          labelPadding: const EdgeInsets.symmetric(horizontal: 4),
          tabs: [
            for (var i = 0; i < 3; i++)
              Tab(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: Text(tabNames[i], overflow: TextOverflow.ellipsis)),
                    if (isNew && visited.contains(i) && i != tab.index) ...[const SizedBox(width: 5), PopIn(child: Icon(Icons.check_rounded, size: 15, color: p.accent))],
                  ],
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          // Next turns into Save once every tab has been seen.
          child: FadeSwap(
            id: next != null,
            alignment: Alignment.center,
            child: next != null
              ? Row(
                  children: [
                    if (tab.index > 0) ...[
                      Expanded(
                        child: OutlinedButton(onPressed: () => tab.animateTo(tab.index - 1), child: const Text('Back')),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: () => _next(next),
                        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12)),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [Flexible(child: Text('Next: ${tabNames[next]}', textAlign: TextAlign.center)), const SizedBox(width: 6), const Icon(Icons.arrow_forward_rounded, size: 18)],
                        ),
                      ),
                    ),
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(onPressed: () => _save(), child: const Text('Save')),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
                        onPressed: () => _save(andConnect: true),
                        child: const Text('Save & connect', textAlign: TextAlign.center),
                      ),
                    ),
                  ],
                ),
          ),
        ),
      ),
      body: TabBarView(
        controller: tab,
        children: [
          _form([
            _field(label, 'Label', hint: 'web-01'),
            _field(address, 'Address', hint: 'example.com or 10.0.0.5', keyboard: TextInputType.url),
            _field(port, 'Port', hint: '${inherited.port == 0 ? 22 : inherited.port}', keyboard: TextInputType.number),
            DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: db.group(h.group) == null ? null : h.group,
              decoration: const InputDecoration(labelText: 'Group'),
              items: [
                const DropdownMenuItem(value: null, child: Text('No group')),
                for (final g in db.groups) DropdownMenuItem(value: g.id, child: Text(db.groupPath(g.id), overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => h.group = v),
            ),
            TagInput(key: tagKey, tags: h.tags, suggestions: s.allTags, onChanged: (t) => h.tags = t),
            _field(notes, 'Notes', lines: 3),
          ]),
          _form([
            _field(user, 'Username', hint: inherited.username.isNotEmpty ? '${inherited.username} (from group)' : 'root'),
            TextField(
              controller: pass,
              obscureText: hidePass,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'Password',
                hintText: inherited.password.isNotEmpty ? 'From group' : 'Optional — asked when needed',
                suffixIcon: IconButton(
                  tooltip: hidePass ? 'Show password' : 'Hide password',
                  icon: SwapIcon(hidePass ? Icons.visibility_rounded : Icons.visibility_off_rounded, size: 20),
                  onPressed: () => setState(() => hidePass = !hidePass),
                ),
              ),
            ),
            DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: db.key(h.keyId) == null ? null : h.keyId,
              decoration: InputDecoration(labelText: 'SSH key', helperText: h.keyId == null && inherited.keyId != null ? 'Group key: ${db.key(inherited.keyId)?.label ?? ''}' : null),
              items: [
                const DropdownMenuItem(value: null, child: Text('None')),
                for (final k in db.keys) DropdownMenuItem(value: k.id, child: Text('${k.label}  ·  ${k.algorithm}', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => h.keyId = v),
            ),
            DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: db.host(h.jumpHostId) == null ? null : h.jumpHostId,
              decoration: InputDecoration(
                labelText: 'Jump server',
                helperText: 'Connect through this server first (ProxyJump)',
                helperStyle: TextStyle(color: p.faint),
              ),
              items: [
                const DropdownMenuItem(value: null, child: Text('None — connect directly')),
                for (final x in hostChoices) DropdownMenuItem(value: x.id, child: Text(x.displayLabel, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => h.jumpHostId = v),
            ),
          ]),
          _form([
            _field(startup, 'Startup command', hint: 'Run after login, e.g. tmux attach || tmux', mono: true),
            _field(env, 'Environment', hint: 'NAME=value, one per line', lines: 3, mono: true),
            _field(keepalive, 'Keepalive (seconds)', hint: '30, 0 = off', keyboard: TextInputType.number),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: schemeNames.contains(h.colorScheme) ? h.colorScheme : '',
              decoration: const InputDecoration(labelText: 'Terminal colours'),
              items: [
                const DropdownMenuItem(value: '', child: Text('App default')),
                for (final n in schemeNames) DropdownMenuItem(value: n, child: Text(n)),
              ],
              onChanged: (v) => setState(() => h.colorScheme = v ?? ''),
            ),
          ]),
        ],
      ),
      ),
    );
  }

  Widget _form(List<Widget> children) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
    children: [for (final c in children) Padding(padding: const EdgeInsets.only(bottom: 14), child: c)],
  );

  Widget _field(TextEditingController c, String label, {String? hint, TextInputType? keyboard, int lines = 1, bool mono = false}) => TextField(
    controller: c,
    keyboardType: lines > 1 ? TextInputType.multiline : keyboard,
    maxLines: lines,
    minLines: 1,
    autocorrect: false,
    style: mono ? const TextStyle(fontFamily: 'CascadiaMono', fontSize: 14) : null,
    decoration: InputDecoration(labelText: label, hintText: hint),
  );
}

/// Groups hold defaults their servers inherit when theirs are empty.
class GroupForm extends StatefulWidget {
  final Group group;
  const GroupForm({super.key, required this.group});

  @override
  State<GroupForm> createState() => _GroupFormState();
}

class _GroupFormState extends State<GroupForm> {
  late final Group g = Group.fromJson(widget.group.toJson());
  late final name = TextEditingController(text: g.name);
  late final user = TextEditingController(text: g.username);
  late final port = TextEditingController(text: g.port == 0 ? '' : '${g.port}');
  late final pass = TextEditingController(text: g.password);
  late final String _initial = _snapshot();

  @override
  void initState() {
    super.initState();
    _initial;
  }

  void _fill(Group x) {
    x.name = name.text.trim();
    x.username = user.text.trim();
    x.port = int.tryParse(port.text.trim()) ?? 0;
    x.password = pass.text;
  }

  String _snapshot() => jsonEncode(_filled().toJson());

  Group _filled() {
    final x = Group.fromJson(g.toJson());
    _fill(x);
    return x;
  }

  bool get _dirty => _snapshot() != _initial;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final db = s.db;
    final exists = db.group(g.id) != null;
    // A group cannot sit inside itself or one of its children.
    final parents = db.groups.where((x) => !db.groupChain(x.id).any((c) => c.id == g.id)).toList();
    return UnsavedGuard(
      dirty: () => _dirty,
      child: Scaffold(
      appBar: AppBar(
        title: Text(exists ? 'Edit group' : 'New group'),
        actions: [
          if (exists)
            IconButton(
              tooltip: 'Delete group',
              icon: Icon(Icons.delete_outline_rounded, color: p.red),
              onPressed: () async {
                if (await confirm(context, title: 'Delete group “${g.name}”?', body: 'Its servers and sub-groups move up one level.')) {
                  s.deleteGroup(g.id);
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
              if (name.text.trim().isEmpty) return toast(context, 'Give the group a name.');
              if (port.text.trim().isNotEmpty && !validPort(port.text, allowZero: true)) {
                return toast(context, 'Enter a port from 1 to 65535 or leave it blank.');
              }
              if (exists && _dirty && !await confirmSave(context, 'group “${widget.group.name}”')) return;
              if (!context.mounted) return;
              _fill(g);
              s.saveGroup(g);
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
            controller: name,
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: db.group(g.parent) == null ? null : g.parent,
            decoration: const InputDecoration(labelText: 'Inside'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Top level')),
              for (final x in parents) DropdownMenuItem(value: x.id, child: Text(db.groupPath(x.id), overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => g.parent = v),
          ),
          const SizedBox(height: 22),
          Text(
            'DEFAULTS FOR ITS SERVERS',
            style: TextStyle(fontSize: 11.5, letterSpacing: 0.8, fontWeight: FontWeight.w600, color: p.faint),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: user,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Username'),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: port,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Port'),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: pass,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Password'),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: db.key(g.keyId) == null ? null : g.keyId,
            decoration: const InputDecoration(labelText: 'SSH key'),
            items: [
              const DropdownMenuItem(value: null, child: Text('None')),
              for (final k in db.keys) DropdownMenuItem(value: k.id, child: Text(k.label, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => g.keyId = v),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: db.host(g.jumpHostId) == null ? null : g.jumpHostId,
            decoration: const InputDecoration(labelText: 'Jump server'),
            items: [
              const DropdownMenuItem(value: null, child: Text('None')),
              for (final x in db.hosts) DropdownMenuItem(value: x.id, child: Text(x.displayLabel, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => g.jumpHostId = v),
          ),
        ],
      ),
      ),
    );
  }
}

extension on Host {
  /// Copies the form's fields into this server.
  void _fill(_HostFormState f, {bool commitTags = true}) {
    label = f.label.text.trim();
    address = f.address.text.trim();
    port = int.tryParse(f.port.text.trim()) ?? 0;
    username = f.user.text.trim();
    password = f.pass.text;
    if (commitTags) tags = f.tagKey.currentState?.commit() ?? tags;
    startupCommand = f.startup.text;
    keepalive = int.tryParse(f.keepalive.text.trim()) ?? 30;
    notes = f.notes.text;
    env = f.env.text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.contains('='))
        .map((l) => [l.substring(0, l.indexOf('=')).trim(), l.substring(l.indexOf('=') + 1)])
        .where((p) => p[0].isNotEmpty)
        .toList();
  }
}

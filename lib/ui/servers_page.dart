import 'dart:io';

import 'package:flutter/material.dart';

import '../main.dart';
import '../model.dart';
import '../theme.dart';
import 'dialogs.dart';
import 'host_form.dart';
import 'motion.dart';
import 'sftp_page.dart';
import 'terminal_page.dart';
import 'widgets.dart';
import 'brand.dart';

class ServersPage extends StatefulWidget {
  final bool active;
  const ServersPage({super.key, this.active = true});

  @override
  State<ServersPage> createState() => _ServersPageState();
}

class _ServersPageState extends State<ServersPage> {
  final query = TextEditingController();
  String? groupId; // the group being browsed; null = top level
  String sort = 'name';
  String? tag;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Deleting a group (also via sync) must not leave new items under a missing parent.
    final db = AppScope.of(context).db;
    groupId = db.group(groupId)?.id;
    if (tag != null && !db.hosts.any((h) => h.tags.contains(tag))) tag = null;
    if (db.hosts.isEmpty && query.text.isNotEmpty) query.clear();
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
    final db = s.db;
    final ql = query.text.trim().toLowerCase();
    final searching = ql.isNotEmpty || tag != null;

    bool match(Host h) {
      if (tag != null && !h.tags.contains(tag)) return false;
      if (ql.isEmpty) return true;
      return h.displayLabel.toLowerCase().contains(ql) ||
          h.address.toLowerCase().contains(ql) ||
          h.username.toLowerCase().contains(ql) ||
          h.tags.any((t) => t.toLowerCase().contains(ql)) ||
          db.groupPath(h.group).toLowerCase().contains(ql);
    }

    final hosts = s.sortedHosts(sort).where((h) => searching ? match(h) : h.group == groupId).toList();
    final groups = searching ? <Group>[] : (db.groups.where((g) => g.parent == groupId).toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())));
    final current = db.group(groupId);
    final tags = s.allTags;
    final empty = db.hosts.isEmpty && db.groups.isEmpty;

    return PopScope(
      canPop: !widget.active || groupId == null,
      onPopInvokedWithResult: (did, _) {
        if (!did && widget.active && groupId != null) setState(() => groupId = current?.parent);
      },
      child: Scaffold(
        appBar: AppBar(
          leading: groupId != null ? BackButton(onPressed: () => setState(() => groupId = current?.parent)) : null,
          titleSpacing: groupId != null ? 0 : 20,
          title: groupId == null
              ? Row(children: [const OctermMark(size: 28), const SizedBox(width: 10), const Flexible(child: Text('Servers', overflow: TextOverflow.ellipsis)), const SizedBox(width: 8), _Count(db.hosts.length)])
              : Text(db.groupPath(groupId), overflow: TextOverflow.ellipsis),
          actions: [
            if (current != null) IconButton(tooltip: 'Edit group', icon: const Icon(Icons.tune_rounded), onPressed: () => editGroup(context, current)),
            PopupMenuButton<String>(
              icon: const Icon(Icons.sort_rounded),
              tooltip: 'Sort',
              initialValue: sort,
              onSelected: (v) => setState(() => sort = v),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'name', child: Text('By name')),
                PopupMenuItem(value: 'recent', child: Text('Recently used')),
                PopupMenuItem(value: 'address', child: Text('By address')),
              ],
            ),
            IconButton(tooltip: 'Quick connect', icon: const Icon(Icons.bolt_rounded), onPressed: () => quickConnect(context)),
            const SizedBox(width: 4),
          ],
        ),
        floatingActionButton: empty ? null : FloatingActionButton.extended(
          heroTag: null,
          onPressed: () => _add(context),
          backgroundColor: p.accent,
          foregroundColor: p.onAccent,
          icon: const Icon(Icons.add_rounded),
          label: const Text('New', style: TextStyle(fontWeight: FontWeight.w600)),
        ),
        // Opening a group (or going back) cross-fades the list, and its rows ease in again.
        body: FadeSwap(
          id: empty ? '-' : 'group:$groupId',
          child: empty
              ? EmptyState(
                  icon: Icons.dns_rounded,
                  title: 'No servers yet',
                  action: FilledButton.icon(onPressed: () => _add(context), icon: const Icon(Icons.add_rounded), label: const Text('Add server or group')),
                )
              : ListView(
                  padding: const EdgeInsets.only(bottom: 96),
                  children: [
                    SearchField(controller: query, hint: 'Search servers', onChanged: (_) => setState(() {})),
                    if (tags.isNotEmpty)
                      SizedBox(
                        height: 44,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                          children: [
                            for (final t in tags)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: FilterChip(
                                  label: Text(t),
                                  avatar: Dot(p.tagColor(t)),
                                  selected: tag == t,
                                  showCheckmark: false,
                                  visualDensity: VisualDensity.compact,
                                  onSelected: (on) => setState(() => tag = on ? t : null),
                                ),
                              ),
                          ],
                        ),
                      ),
                    if (groups.isNotEmpty) ...[const SectionLabel('Groups'), for (final (i, g) in groups.indexed) _GroupTile(g, index: i, onTap: () => setState(() => groupId = g.id))],
                    if (hosts.isNotEmpty) SectionLabel(searching ? 'Results' : 'Servers'),
                    for (final (i, h) in hosts.indexed) _HostTile(h, index: groups.length + i, showGroup: searching),
                    if (searching && hosts.isEmpty)
                      NoMatches('No matching servers', onClear: () => setState(() {
                        query.clear();
                        tag = null;
                      }))
                    else if (hosts.isEmpty && groups.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(40),
                        child: Text(
                          'This group is empty.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: p.dim),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }

  void _add(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.dns_rounded),
              title: const Text('New server'),
              onTap: () {
                Navigator.pop(ctx);
                openHostForm(context, groupId: groupId);
              },
            ),
            ListTile(
              leading: const Icon(Icons.create_new_folder_rounded),
              title: const Text('New group'),
              onTap: () {
                Navigator.pop(ctx);
                editGroup(context, Group(id: newId('grp'), parent: groupId));
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  final int n;
  const _Count(this.n);
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: p.control,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.border),
      ),
      child: Text(
        '$n',
        style: TextStyle(fontSize: 12, color: p.dim, fontFamily: 'Inter'),
      ),
    );
  }
}

class _GroupTile extends StatelessWidget {
  final Group g;
  final VoidCallback onTap;
  final int index;
  const _GroupTile(this.g, {required this.onTap, this.index = 0});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final n = s.db.hostsInTree(g.id);
    final sub = ['$n server${n == 1 ? '' : 's'}', if (g.username.isNotEmpty) g.username].join('  ·  ');
    return Tile(
      index: index,
      onTap: onTap,
      onLongPress: () => editGroup(context, g),
      child: Row(
        children: [
          IconBox(Icons.folder_rounded, color: p.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(g.name.isEmpty ? 'Untitled group' : g.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                const SizedBox(height: 2),
                Text(sub, style: TextStyle(color: p.dim, fontSize: 13)),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: p.faint),
        ],
      ),
    );
  }
}

class _HostTile extends StatelessWidget {
  final Host h;
  final bool showGroup;
  final int index;
  const _HostTile(this.h, {this.showGroup = false, this.index = 0});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final eff = s.db.effective(h);
    final live = s.sessions.any((x) => x.host.id == h.id && x.live);
    final jump = s.db.host(eff.jumpHostId);
    return Tile(
      index: index,
      onTap: () => connect(context, h),
      onLongPress: () => hostActions(context, h),
      child: Row(
        children: [
          HostAvatar(h),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        h.displayLabel,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (live) ...[const SizedBox(width: 6), Dot(p.green, size: 7, pulse: true)],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  eff.endpoint,
                  style: TextStyle(color: p.dim, fontSize: 13),
                  overflow: TextOverflow.ellipsis,
                ),
                if (h.tags.isNotEmpty || jump != null || (showGroup && h.group != null)) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      if (showGroup && h.group != null) Text(s.db.groupPath(h.group), style: TextStyle(color: p.faint, fontSize: 12)),
                      for (final t in h.tags) TagChip(t),
                      if (jump != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.alt_route_rounded, size: 13, color: p.faint),
                            const SizedBox(width: 3),
                            Flexible(child: Text('via ${jump.displayLabel}', overflow: TextOverflow.ellipsis, style: TextStyle(color: p.faint, fontSize: 12))),
                          ],
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (eff.keyId != null)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Icon(Icons.key_rounded, size: 16, color: p.faint),
            ),
          IconButton(
            tooltip: 'Actions for ${h.displayLabel}',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.more_vert_rounded, color: p.dim),
            onPressed: () => hostActions(context, h),
          ),
        ],
      ),
    );
  }
}

void connect(BuildContext context, Host h, {String? then}) {
  final s = AppScope.read(context);
  final eff = s.db.effective(h);
  if (eff.address.trim().isEmpty) {
    toast(context, 'This server has no address.');
    return;
  }
  final session = s.openSession(h, then: then);
  Navigator.push(context, MaterialPageRoute(builder: (_) => TerminalPage(initial: session)));
}

void hostActions(BuildContext context, Host h) {
  final s = AppScope.read(context);
  final p = Pal.of(context);
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Row(
              children: [
                HostAvatar(h, size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(h.displayLabel, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                      Text(s.db.effective(h).endpoint, style: TextStyle(color: p.dim, fontSize: 13)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.terminal_rounded),
            title: const Text('Connect'),
            onTap: () {
              Navigator.pop(ctx);
              connect(context, h);
            },
          ),
          ListTile(
            leading: const Icon(Icons.compare_arrows_rounded),
            title: const Text('SFTP'),
            subtitle: const Text('Phone and server, side by side'),
            onTap: () {
              Navigator.pop(ctx);
              openSftp(context, h);
            },
          ),
          ListTile(
            leading: const Icon(Icons.folder_open_rounded),
            title: const Text('File manager'),
            subtitle: const Text('Files on the server'),
            onTap: () {
              Navigator.pop(ctx);
              openFiles(context, h);
            },
          ),
          ListTile(
            leading: const Icon(Icons.edit_rounded),
            title: const Text('Edit'),
            onTap: () {
              Navigator.pop(ctx);
              openHostForm(context, host: h);
            },
          ),
          ListTile(
            leading: const Icon(Icons.copy_all_rounded),
            title: const Text('Duplicate'),
            onTap: () {
              Navigator.pop(ctx);
              final c = s.duplicateHost(h);
              openHostForm(context, host: c);
            },
          ),
          ListTile(
            leading: Icon(Icons.delete_outline_rounded, color: p.red),
            title: Text('Delete', style: TextStyle(color: p.red)),
            onTap: () async {
              Navigator.pop(ctx);
              if (await confirm(context, title: 'Delete ${h.displayLabel}?', body: 'Its tunnels are removed too.')) s.deleteHost(h.id);
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

/// `user@host:port` → a one-off connection, saved so it shows under Recent.
Future<void> quickConnect(BuildContext context) async {
  final s = AppScope.read(context);
  final text = await promptText(context, title: 'Quick connect', label: 'user@host or user@host:port', action: 'Connect', keyboard: TextInputType.url);
  if (text == null || !context.mounted) return;
  final h = quickConnectHost(s.db, text);
  if (h == null) return toast(context, 'Enter a server address with an optional port from 1 to 65535.');
  if (!s.db.hosts.contains(h)) s.saveHost(h);
  connect(context, h);
}

Host? quickConnectHost(Db db, String input) {
  final text = input.trim().replaceFirst(RegExp(r'^ssh\s+'), '');
  final at = text.lastIndexOf('@');
  if (at == 0 || RegExp(r'\s').hasMatch(text)) return null;
  final user = at < 0 ? '' : text.substring(0, at);
  if (user.contains(':') || user.contains('/')) return null;
  final target = text.substring(at + 1);
  // Only a bracketed IPv6 literal can be followed by a separate port.
  var address = target;
  var port = 0;
  if (target.startsWith('[') || target.indexOf(':') == target.lastIndexOf(':')) {
    final parts = RegExp(r'^(?:\[([^\]]+)\]|([^:\[\]/?#]+))(?::([0-9]+))?$').firstMatch(target);
    if (parts == null) return null;
    address = parts[1] ?? parts[2]!;
    if (parts[3] != null) {
      port = int.tryParse(parts[3]!) ?? 0;
      if (port < 1 || port > 65535) return null;
    }
  }
  if ((address.contains(':') || target.startsWith('[')) && InternetAddress.tryParse(address)?.type != InternetAddressType.IPv6) return null;
  final candidate = Host.blank()
    ..address = address
    ..port = port
    ..username = user;
  final targetHost = db.effective(candidate);
  for (final h in db.hosts) {
    if (h.address.toLowerCase() != address.toLowerCase()) continue;
    final saved = db.effective(h);
    if (saved.port == targetHost.port && (targetHost.username.isEmpty || saved.username == targetHost.username)) return h;
  }
  return candidate;
}

Future<void> editGroup(BuildContext context, Group g) async {
  await Navigator.push(context, MaterialPageRoute(builder: (_) => GroupForm(group: g)));
}

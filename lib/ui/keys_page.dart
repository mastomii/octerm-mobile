import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart';
import '../model.dart';
import '../ssh/session.dart' show describeError;
import '../ssh/keys.dart';
import '../theme.dart';
import 'dialogs.dart';
import 'widgets.dart';

class KeysPage extends StatelessWidget {
  const KeysPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final keys = [...s.db.keys]..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    return Scaffold(
      appBar: AppBar(title: const Text('Keys')),
      floatingActionButton: keys.isEmpty ? null : FloatingActionButton.extended(
        heroTag: null,
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add key', style: TextStyle(fontWeight: FontWeight.w600)),
        onPressed: () => _add(context),
      ),
      body: keys.isEmpty
          ? EmptyState(
              icon: Icons.key_rounded,
              title: 'No keys yet',
              action: FilledButton.icon(onPressed: () => _add(context), icon: const Icon(Icons.add_rounded), label: const Text('Add key')),
            )
          : ListView(
              padding: const EdgeInsets.only(top: 8, bottom: 96),
              children: [
                for (final (i, k) in keys.indexed)
                  Tile(
                    index: i,
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => KeyDetail(keyId: k.id))),
                    child: Row(
                      children: [
                        IconBox(Icons.key_rounded, color: p.amber),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(k.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                              const SizedBox(height: 2),
                              Text('${k.algorithm}${k.encrypted ? '  ·  passphrase' : ''}', style: TextStyle(color: p.dim, fontSize: 13)),
                              const SizedBox(height: 2),
                              Text(
                                k.fingerprint,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: 'CascadiaMono', color: p.faint, fontSize: 11.5),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: p.faint),
                      ],
                    ),
                  ),
              ],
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
              leading: const Icon(Icons.auto_awesome_rounded),
              title: const Text('Generate Ed25519 key'),
              subtitle: const Text('Fast, small and widely supported'),
              onTap: () {
                Navigator.pop(ctx);
                _generate(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.content_paste_rounded),
              title: const Text('Import from text'),
              subtitle: const Text('Paste a private key'),
              onTap: () {
                Navigator.pop(ctx);
                Navigator.push(context, MaterialPageRoute(builder: (_) => const ImportKeyPage()));
              },
            ),
            ListTile(
              leading: const Icon(Icons.file_open_rounded),
              title: const Text('Import from file'),
              subtitle: const Text('id_ed25519, id_rsa, *.pem'),
              onTap: () async {
                Navigator.pop(ctx);
                final f = await FilePicker.pickFile(dialogTitle: 'Private key');
                if (f == null || !context.mounted) return;
                final text = utf8.decode(await f.xFile.readAsBytes(), allowMalformed: true);
                if (!context.mounted) return;
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ImportKeyPage(initial: text, name: f.name),
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _generate(BuildContext context) async {
    final s = AppScope.read(context);
    final name = await promptText(context, title: 'New Ed25519 key', label: 'Name', initial: 'Phone key', action: 'Generate');
    if (name == null || !context.mounted) return;
    final k = await generateEd25519(label: name.trim().isEmpty ? 'Phone key' : name.trim(), comment: 'octerm-mobile');
    s.saveKey(k);
    if (context.mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => KeyDetail(keyId: k.id)));
  }
}

class ImportKeyPage extends StatefulWidget {
  final String initial;
  final String name;
  const ImportKeyPage({super.key, this.initial = '', this.name = ''});

  @override
  State<ImportKeyPage> createState() => _ImportKeyPageState();
}

class _ImportKeyPageState extends State<ImportKeyPage> {
  late final text = TextEditingController(text: widget.initial);
  late final label = TextEditingController(text: widget.name);
  final pass = TextEditingController();
  bool needsPass = false;
  bool savePass = true;
  String? error;

  @override
  void initState() {
    super.initState();
    if (widget.initial.isNotEmpty) {
      needsPass = importKeyNeedsPassphrase(widget.initial);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Import key')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(onPressed: _import, child: const Text('Import')),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: label,
            decoration: const InputDecoration(labelText: 'Name', hintText: 'From the key comment if empty'),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: text,
            maxLines: 10,
            minLines: 6,
            autocorrect: false,
            enableSuggestions: false,
            style: const TextStyle(fontFamily: 'CascadiaMono', fontSize: 11.5),
            decoration: InputDecoration(
              labelText: 'Private key',
              alignLabelWithHint: true,
              hintText: '-----BEGIN OPENSSH PRIVATE KEY-----\n…',
              suffixIcon: IconButton(
                tooltip: 'Paste private key',
                icon: const Icon(Icons.content_paste_rounded),
                onPressed: () async {
                  final d = await Clipboard.getData('text/plain');
                  if (d?.text != null) setState(() => text.text = d!.text!);
                },
              ),
            ),
          ),
          if (needsPass) ...[
            const SizedBox(height: 14),
            TextField(
              controller: pass,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Passphrase'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: savePass,
              onChanged: (v) => setState(() => savePass = v),
              title: const Text('Remember passphrase'),
              subtitle: Text('Otherwise you are asked on each connection', style: TextStyle(color: p.dim, fontSize: 12.5)),
            ),
          ],
          if (error != null) ...[const SizedBox(height: 12), Text(error!, style: TextStyle(color: p.red))],
        ],
      ),
    );
  }

  void _import() {
    final s = AppScope.read(context);
    try {
      final k = importKey(text.text, label: label.text.trim(), passphrase: pass.text, savePassphrase: savePass);
      final matches = s.db.keys.where((x) => x.fingerprint == k.fingerprint);
      if (matches.any((x) => x.private.isNotEmpty)) {
        setState(() => error = 'This key is already in your list.');
        return;
      }
      // A backup without secrets still links hosts and groups to the public key's ID.
      final placeholder = matches.firstOrNull;
      if (placeholder != null) {
        k.id = placeholder.id;
        k.created = placeholder.created;
        if (placeholder.label.isNotEmpty) k.label = placeholder.label;
      }
      s.saveKey(k);
      Navigator.pop(context);
      toast(context, 'Key imported');
    } on KeyImportError catch (e) {
      setState(() {
        error = e.message;
        if (e.needsPassphrase) needsPass = true;
      });
    }
  }
}

class KeyDetail extends StatelessWidget {
  final String keyId;
  const KeyDetail({super.key, required this.keyId});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final k = s.db.key(keyId);
    if (k == null) return const Scaffold();
    final users = s.db.hosts.where((h) => s.db.effective(h).keyId == k.id).toList();
    final groups = s.db.groups.where((g) => g.keyId == k.id).length;
    final affected = [
      if (users.isNotEmpty) '${users.length} server${users.length == 1 ? '' : 's'}',
      if (groups > 0) '$groups group${groups == 1 ? '' : 's'}',
    ].join(' and ');
    final install = 'mkdir -p ~/.ssh && chmod 700 ~/.ssh && echo "${k.public}" >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys';
    Widget block(String title, String value, {String? copyLabel}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              title.toUpperCase(),
              style: TextStyle(fontSize: 11.5, letterSpacing: 0.8, fontWeight: FontWeight.w600, color: p.faint),
            ),
            const Spacer(),
            TextButton.icon(onPressed: () => copyText(context, value, copyLabel ?? 'Copied'), icon: const Icon(Icons.copy_rounded, size: 16), label: const Text('Copy')),
          ],
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: p.control,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: p.border),
          ),
          child: SelectableText(
            value,
            style: TextStyle(fontFamily: 'CascadiaMono', fontSize: 12, color: p.text, height: 1.35),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(k.label),
        actions: [
          IconButton(
            tooltip: 'Rename key',
            icon: const Icon(Icons.edit_rounded),
            onPressed: () async {
              final n = await promptText(context, title: 'Rename key', initial: k.label);
              if (n == null || n.trim().isEmpty || n.trim() == k.label || !context.mounted) return;
              if (!await confirmSave(context, 'key “${k.label}”', body: 'It will be called “${n.trim()}”. With sync on, your other devices get the new name too.')) return;
              k.label = n.trim();
              s.saveKey(k);
            },
          ),
          IconButton(
            tooltip: 'Delete key',
            icon: Icon(Icons.delete_outline_rounded, color: p.red),
            onPressed: () async {
              if (await confirm(context, title: 'Delete “${k.label}”?', body: affected.isEmpty ? 'This cannot be undone.' : 'This removes the key from $affected.')) {
                s.deleteKey(k.id);
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              IconBox(Icons.key_rounded, color: p.amber, size: 48),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(k.algorithm, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                    Text(k.encrypted ? 'Protected by a passphrase' : 'No passphrase', style: TextStyle(color: p.dim, fontSize: 13)),
                    if (users.isNotEmpty) Text('Used by ${users.map((h) => h.displayLabel).join(', ')}', style: TextStyle(color: p.dim, fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          block('Fingerprint', k.fingerprint),
          block('Public key', k.public, copyLabel: 'Public key copied'),
          block('Install command', install, copyLabel: 'Command copied — paste it in a terminal on the server'),
          FilledButton.icon(onPressed: s.db.hosts.isEmpty ? null : () => _installOn(context, k, install), icon: const Icon(Icons.upload_rounded), label: const Text('Install on a server…')),
          const SizedBox(height: 10),
          Text('Logs in once (with the server’s password), adds this key to authorized_keys and sets the server to use it.', style: TextStyle(color: p.dim, fontSize: 13, height: 1.4)),
        ],
      ),
    );
  }
}

Future<void> _installOn(BuildContext context, SshKey k, String command) async {
  final s = AppScope.read(context);
  final hosts = s.sortedHosts('recent');
  final h = await showModalBottomSheet<Host>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      builder: (ctx, sc) => ListView(
        controller: sc,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              'Install on…',
              style: TextStyle(fontFamily: 'SpaceGrotesk', fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
          for (final h in hosts) ListTile(leading: HostAvatar(h, size: 34), title: Text(h.displayLabel), subtitle: Text(s.db.effective(h).endpoint), onTap: () => Navigator.pop(ctx, h)),
        ],
      ),
    ),
  );
  if (h == null || !context.mounted) return;
  final ok = await confirm(
    context,
    title: 'Install “${k.label}” on ${h.displayLabel}?',
    body: 'Its public key is added to ~/.ssh/authorized_keys on the server, and ${h.displayLabel} logs in with this key from now on.',
    action: 'Install',
    danger: false,
  );
  if (!ok || !context.mounted) return;
  final eff = s.db.effective(h)..keyId = null; // log in the old way to put the key in place
  try {
    toast(context, 'Connecting to ${h.displayLabel}…');
    final client = await s.connector().open(eff);
    final r = await client.runWithResult(command, stderr: true);
    client.close();
    if ((r.exitCode ?? 0) != 0) throw StateError(utf8.decode(r.output, allowMalformed: true).trim());
    h.keyId = k.id;
    s.saveHost(h);
    if (context.mounted) toast(context, 'Installed on ${h.displayLabel} — it now logs in with “${k.label}”.');
  } catch (e) {
    if (context.mounted) toast(context, 'Could not install: ${describeError(e)}');
  }
}

bool importKeyNeedsPassphrase(String pem) {
  try {
    importKey(pem);
    return false;
  } on KeyImportError catch (e) {
    return e.needsPassphrase;
  }
}

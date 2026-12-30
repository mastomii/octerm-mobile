import 'package:flutter/material.dart';

import '../main.dart';
import '../model.dart';
import '../theme.dart';
import 'dialogs.dart';
import 'servers_page.dart' show connect;
import 'motion.dart';
import 'widgets.dart';

/// Saved commands with `{{name}}` placeholders, filled at run time.
class SnippetsPage extends StatefulWidget {
  const SnippetsPage({super.key});

  @override
  State<SnippetsPage> createState() => _SnippetsPageState();
}

class _SnippetsPageState extends State<SnippetsPage> {
  final query = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppScope.of(context).db.snippets.isEmpty && query.text.isNotEmpty) query.clear();
  }

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  void _add() => Navigator.push(context, MaterialPageRoute(builder: (_) => SnippetForm(snippet: Snippet(id: newId('snip')))));

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final ql = query.text.trim().toLowerCase();
    final list = s.db.snippets.where((x) => ql.isEmpty || x.label.toLowerCase().contains(ql) || x.script.toLowerCase().contains(ql)).toList()
      ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    return Scaffold(
      appBar: AppBar(title: const Text('Commands')),
      floatingActionButton: s.db.snippets.isEmpty ? null : FloatingActionButton(
        tooltip: 'New command',
        heroTag: null,
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        onPressed: _add,
        child: const Icon(Icons.add_rounded),
      ),
      body: s.db.snippets.isEmpty
          ? EmptyState(
              icon: Icons.code_rounded,
              title: 'No saved commands',
              action: FilledButton.icon(onPressed: _add, icon: const Icon(Icons.add_rounded), label: const Text('New command')),
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                SearchField(controller: query, hint: 'Search commands', onChanged: (_) => setState(() {})),
                const SizedBox(height: 8),
                if (list.isEmpty) NoMatches('No matching commands', onClear: () => setState(query.clear)),
                for (final (i, x) in list.indexed)
                  Tile(
                    index: i,
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SnippetForm(snippet: x))),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(x.label.isEmpty ? 'Untitled' : x.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                              if (x.description.isNotEmpty) ...[const SizedBox(height: 2), Text(x.description, style: TextStyle(color: p.dim, fontSize: 13))],
                              const SizedBox(height: 8),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: p.control,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: p.border),
                                ),
                                child: Text(
                                  x.script,
                                  maxLines: 4,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontFamily: 'CascadiaMono', fontSize: 12.5, color: p.text),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Run on a server',
                          icon: Icon(Icons.play_arrow_rounded, color: p.accent),
                          onPressed: () => _runOn(context, x),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  Future<void> _runOn(BuildContext context, Snippet x) async {
    final s = AppScope.read(context);
    final text = await renderSnippet(context, x);
    if (text == null || !context.mounted) return;
    final hosts = s.sortedHosts('recent');
    if (hosts.isEmpty) return toast(context, 'Add a server first.');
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
                'Run on…',
                style: TextStyle(fontFamily: 'SpaceGrotesk', fontSize: 18, fontWeight: FontWeight.w600),
              ),
            ),
            for (final h in hosts) ListTile(leading: HostAvatar(h, size: 34), title: Text(h.displayLabel), subtitle: Text(s.db.effective(h).endpoint), onTap: () => Navigator.pop(ctx, h)),
          ],
        ),
      ),
    );
    if (h == null || !context.mounted) return;
    final cmd = text.replaceAll('\n', '\r');
    connect(context, h, then: cmd.endsWith('\r') ? cmd : '$cmd\r');
  }
}

/// Ask for the snippet's placeholders; returns the finished command.
Future<String?> renderSnippet(BuildContext context, Snippet x) async {
  final vars = x.variables;
  if (vars.isEmpty) return x.script;
  final ctrls = {for (final v in vars) v: TextEditingController()};
  final p = Pal.of(context);
  final ok = await showAppDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(x.label.isEmpty ? 'Fill in' : x.label),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, v) in vars.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextField(
                  controller: ctrls[v],
                  autofocus: i == 0,
                  autocorrect: false,
                  decoration: InputDecoration(labelText: v),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text('Cancel', style: TextStyle(color: p.dim)),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Run'),
        ),
      ],
    ),
  );
  if (ok != true) return null;
  return x.render({for (final e in ctrls.entries) e.key: e.value.text});
}

/// Pick a saved command (from inside a terminal) and fill it in.
Future<String?> pickAndRenderSnippet(BuildContext context) async {
  final s = AppScope.read(context);
  if (s.db.snippets.isEmpty) {
    toast(context, 'No saved commands yet — add some under Commands.');
    return null;
  }
  final p = Pal.of(context);
  final list = [...s.db.snippets]..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
  final x = await showModalBottomSheet<Snippet>(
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
              'Run a command',
              style: TextStyle(fontFamily: 'SpaceGrotesk', fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
          for (final x in list)
            ListTile(
              title: Text(x.label.isEmpty ? 'Untitled' : x.label),
              subtitle: Text(
                x.script,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: 'CascadiaMono', fontSize: 12, color: p.dim),
              ),
              onTap: () => Navigator.pop(ctx, x),
            ),
        ],
      ),
    ),
  );
  if (x == null || !context.mounted) return null;
  return renderSnippet(context, x);
}

class SnippetForm extends StatefulWidget {
  final Snippet snippet;
  const SnippetForm({super.key, required this.snippet});

  @override
  State<SnippetForm> createState() => _SnippetFormState();
}

class _SnippetFormState extends State<SnippetForm> {
  late final label = TextEditingController(text: widget.snippet.label);
  late final script = TextEditingController(text: widget.snippet.script);
  late final desc = TextEditingController(text: widget.snippet.description);
  late final String _initial = _snapshot();

  @override
  void initState() {
    super.initState();
    _initial;
  }

  String _snapshot() => '${label.text}\u0000${script.text}\u0000${desc.text}';

  bool get _dirty => _snapshot() != _initial;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final exists = s.db.snippets.any((x) => x.id == widget.snippet.id);
    final vars = Snippet(id: '', script: script.text).variables;
    return UnsavedGuard(
      dirty: () => _dirty,
      child: Scaffold(
        appBar: AppBar(
          title: Text(exists ? 'Edit command' : 'New command'),
          actions: [
            if (exists)
              IconButton(
                tooltip: 'Delete command',
                icon: Icon(Icons.delete_outline_rounded, color: p.red),
                onPressed: () async {
                  if (await confirm(context, title: 'Delete this command?')) {
                    s.deleteSnippet(widget.snippet.id);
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
                if (script.text.trim().isEmpty) return toast(context, 'Write the command first.');
                if (exists && _dirty && !await confirmSave(context, 'command “${widget.snippet.label}”')) return;
                if (!context.mounted) return;
                final x = widget.snippet
                  ..label = label.text.trim().isEmpty ? script.text.trim().split('\n').first : label.text.trim()
                  ..script = script.text
                  ..description = desc.text.trim();
                s.saveSnippet(x);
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
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: script,
              maxLines: 8,
              minLines: 4,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontFamily: 'CascadiaMono', fontSize: 14),
              decoration: const InputDecoration(labelText: 'Command', hintText: 'docker logs -f {{container}}', alignLabelWithHint: true),
            ),
            if (vars.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  Text('Asks for:', style: TextStyle(color: p.dim, fontSize: 13)),
                  for (final v in vars) TagChip(v),
                ],
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: desc,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
          ],
        ),
      ),
    );
  }
}

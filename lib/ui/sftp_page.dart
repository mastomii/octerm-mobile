import 'dart:async';
import 'dart:convert';
import 'dart:math' show max;
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../files/fs.dart';
import '../main.dart';
import '../model.dart';
import '../ssh/session.dart';
import '../theme.dart';
import 'dialogs.dart';
import 'file_pane.dart';
import 'widgets.dart';
import 'motion.dart';

void openFiles(BuildContext context, Host h) => Navigator.push(context, MaterialPageRoute(builder: (_) => FileManagerPage(host: h)));
void openSftp(BuildContext context, Host h) => Navigator.push(context, MaterialPageRoute(builder: (_) => SftpPage(host: h)));

/// The SSH + SFTP connection a files screen owns.
class _Link {
  SSHClient? client;
  SftpClient? sftp;
  AppState? _held;
  bool _closed = false;

  Future<SftpClient> open(AppState s, Host h) async {
    close();
    _closed = false;
    try {
      final ssh = await s.connector().open(s.db.effective(h), onClient: (c) {
        if (_closed) {
          c.close();
        } else {
          client = c;
        }
      });
      if (_closed) {
        ssh.close();
        throw StateError('Closed');
      }
      client = ssh;
      final sf = await ssh.sftp();
      if (_closed) {
        sf.close();
        throw StateError('Closed');
      }
      sftp = sf;
      _held = s..holdFiles(true);
      return sf;
    } catch (_) {
      close();
      rethrow;
    }
  }

  void close() {
    _closed = true;
    sftp?.close();
    client?.close();
    sftp = null;
    client = null;
    _held?.holdFiles(false);
    _held = null;
  }
}

Widget _title(BuildContext context, Host h, String what) {
  final p = Pal.of(context);
  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(h.displayLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'SpaceGrotesk', fontSize: 17, fontWeight: FontWeight.w600)),
    Text(what, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: p.dim)),
  ]);
}

Widget _connecting(BuildContext context, String? error, VoidCallback retry) {
  if (error != null) {
    return Center(child: SingleChildScrollView(
      child: EmptyState(icon: Icons.error_outline_rounded, title: 'Could not connect', body: error, action: OutlinedButton(onPressed: retry, child: const Text('Try again'))),
    ));
  }
  return const Center(child: CircularProgressIndicator());
}

Future<bool> _deleteEntries(BuildContext context, PaneController c, List<FsEntry> items) async {
  if (items.isEmpty) return false;
  final dirs = items.where((e) => e.isDir && !e.isLink).length;
  final what = items.length == 1 ? items.first.name : '${items.length} items';
  final ok = await confirm(context, title: 'Delete $what?', body: dirs > 0 ? 'Folders are deleted with everything in them. This cannot be undone.' : 'This cannot be undone.');
  if (!ok) return false;
  try {
    for (final e in items) {
      await c.fs.delete(e);
    }
  } catch (e) {
    if (context.mounted) toast(context, describeError(e));
  }
  c.clearSelection();
  await c.refresh().catchError((_) {});
  return true;
}

Future<void> _renameEntry(BuildContext context, PaneController c, FsEntry e) async {
  final name = await promptText(context, title: 'Rename', initial: e.name, action: 'Rename');
  if (name == null || name.trim().isEmpty || name.trim() == e.name || !context.mounted) return;
  final ok = await confirm(
    context,
    title: 'Rename ${e.isDir ? 'folder' : 'file'}?',
    body: '“${e.name}” becomes “${name.trim()}”. Anything that uses the old name will no longer find it.',
    action: 'Rename',
    danger: false,
  );
  if (!ok) return;
  try {
    await c.fs.rename(e.path, c.fs.join(c.fs.parent(e.path), name.trim()));
    c.clearSelection();
    await c.refresh();
  } catch (err) {
    if (context.mounted) toast(context, describeError(err));
  }
}

/// A bar of actions for what is selected in a pane.
class _SelectionBar extends StatelessWidget {
  final PaneController c;
  final List<Widget> actions;
  const _SelectionBar({required this.c, required this.actions});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Container(
      decoration: BoxDecoration(color: p.elevated, border: Border(top: BorderSide(color: p.border))),
      padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
      child: Row(children: [
        IconButton(tooltip: 'Clear selection', icon: const Icon(Icons.close_rounded), onPressed: c.clearSelection),
        Expanded(child: Text(
          '${c.selected.length} selected',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontWeight: FontWeight.w600, color: p.text),
        )),
        ...actions,
      ]),
    );
  }
}

// =================================================================================================
// File manager: the server only.
// =================================================================================================

class FileManagerPage extends StatefulWidget {
  final Host host;
  const FileManagerPage({super.key, required this.host});

  @override
  State<FileManagerPage> createState() => _FileManagerPageState();
}

class _FileManagerPageState extends State<FileManagerPage> {
  final link = _Link();
  PaneController? pane;
  String? error;
  String? busy;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  @override
  void dispose() {
    pane?.dispose();
    link.close();
    super.dispose();
  }

  Future<void> _connect() async {
    setState(() => error = null);
    try {
      final sftp = await link.open(AppScope.read(context), widget.host);
      final c = PaneController(RemoteFs(sftp), widget.host.displayLabel);
      await c.start();
      if (!mounted) return;
      setState(() => pane = c);
    } catch (e) {
      if (mounted) setState(() => error = describeError(e));
    }
  }

  SftpClient get sftp => link.sftp!;

  void _edit(FsEntry e) => Navigator.push(context, MaterialPageRoute(builder: (_) => RemoteEditor(sftp: sftp, path: e.path)));

  void _fileActions(FsEntry e) {
    final p = Pal.of(context);
    final c = pane!;
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            title: Text(e.name, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('${e.isDir ? 'Folder' : bytesText(e.size)}${e.mode.isEmpty ? '' : '  ·  ${e.mode}'}', style: TextStyle(color: p.dim)),
          ),
          const Divider(),
          if (!e.isDir && e.size < 2 * 1024 * 1024)
            ListTile(leading: const Icon(Icons.edit_note_rounded), title: const Text('Open in editor'), onTap: () {
              Navigator.pop(ctx);
              _edit(e);
            }),
          if (!e.isDir)
            ListTile(leading: const Icon(Icons.download_rounded), title: const Text('Save to phone…'), onTap: () {
              Navigator.pop(ctx);
              _download(e);
            }),
          ListTile(leading: const Icon(Icons.drive_file_rename_outline_rounded), title: const Text('Rename'), onTap: () {
            Navigator.pop(ctx);
            _renameEntry(context, c, e);
          }),
          ListTile(leading: const Icon(Icons.copy_rounded), title: const Text('Copy path'), onTap: () {
            Navigator.pop(ctx);
            copyText(context, e.path, 'Path copied');
          }),
          ListTile(
            leading: Icon(Icons.delete_outline_rounded, color: p.red),
            title: Text('Delete', style: TextStyle(color: p.red)),
            onTap: () {
              Navigator.pop(ctx);
              _deleteEntries(context, c, [e]);
            },
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  Future<void> _download(FsEntry e) async {
    setState(() => busy = 'Downloading ${e.name}…');
    try {
      final f = await sftp.open(e.path);
      final Uint8List bytes;
      try {
        bytes = await f.readBytes();
      } finally {
        await f.close();
      }
      if (!mounted) return;
      setState(() => busy = null);
      final uri = await FilePicker.saveFile(fileName: e.name, bytes: bytes);
      if (uri != null && mounted) toast(context, 'Saved ${e.name}');
    } catch (err) {
      if (mounted) toast(context, describeError(err));
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  Future<void> _upload() async {
    final c = pane!;
    final dir = c.path;
    final fs = c.fs as RemoteFs;
    final files = await FilePicker.pickFiles(dialogTitle: 'Upload to $dir');
    if (files.isEmpty || !mounted) return;
    for (final pf in files) {
      if (!mounted) return;
      setState(() => busy = 'Uploading ${pf.name}…');
      try {
        final path = fs.join(dir, pf.name);
        final existing = await fs.stat(path);
        if (!mounted) return;
        if (existing != null) {
          final ok = await confirm(context, title: 'Replace “${pf.name}”?', body: 'The file in $dir will be overwritten.', action: 'Replace');
          if (!ok || !mounted) continue;
        }
        final f = await fs.openUpload(path, replace: existing != null);
        try {
          await f.write(pf.xFile.openRead().map(Uint8List.fromList)).done;
        } finally {
          await f.close();
        }
      } catch (e) {
        if (mounted) toast(context, 'Could not upload ${pf.name}: ${describeError(e)}');
      }
    }
    if (!mounted) return;
    setState(() => busy = null);
    if (c.path == dir) await c.refresh().catchError((_) {});
  }

  Future<void> _newFile() async {
    final c = pane!;
    final name = await promptText(context, title: 'New file', action: 'Create');
    if (name == null || name.trim().isEmpty || !mounted) return;
    final full = c.fs.join(c.path, name.trim());
    try {
      final f = await sftp.open(full, mode: SftpFileOpenMode.create | SftpFileOpenMode.write | SftpFileOpenMode.exclusive);
      await f.close();
      await c.refresh();
      if (mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => RemoteEditor(sftp: sftp, path: full)));
    } catch (e) {
      if (mounted) toast(context, describeError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final c = pane;
    final body = c == null
        ? _connecting(context, error, _connect)
        : FilePane(
            c: c,
            onFileTap: _fileActions,
            extraMenu: const [PopupMenuItem(value: 'newfile', child: Text('New file'))],
            onExtraMenu: (v) {
              if (v == 'newfile') _newFile();
            },
          );
    return ListenableBuilder(
      listenable: c ?? ChangeNotifier(),
      builder: (context, _) {
        final selecting = c?.selecting ?? false;
        return PopScope(
          // Back clears a selection, then goes up a folder, then leaves.
          canPop: c == null || (!selecting && (c.path == '/' || c.path.isEmpty)),
          onPopInvokedWithResult: (did, _) {
            if (did || c == null) return;
            selecting ? c.clearSelection() : c.up().catchError((_) {});
          },
          child: Scaffold(
            appBar: AppBar(
              titleSpacing: 0,
              leading: IconButton(tooltip: 'Close', icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.of(context).pop()),
              title: _title(context, widget.host, 'Files on the server'),
              actions: [
                IconButton(
                  tooltip: 'SFTP: phone and server side by side',
                  icon: const Icon(Icons.compare_arrows_rounded),
                  onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => SftpPage(host: widget.host))),
                ),
              ],
            ),
            floatingActionButton: c != null && c.error == null && !selecting
                ? FloatingActionButton(heroTag: null, backgroundColor: p.accent, foregroundColor: p.onAccent, onPressed: busy == null && c.path.isNotEmpty && !c.loading ? _upload : null, tooltip: 'Upload from phone', child: const Icon(Icons.upload_rounded))
                : null,
            bottomNavigationBar: Reveal(
                child: c != null && selecting
                ? SafeArea(
                    child: _SelectionBar(c: c, actions: [
                      if (c.selection.length == 1)
                        IconButton(tooltip: 'Rename', icon: const Icon(Icons.drive_file_rename_outline_rounded), onPressed: () => _renameEntry(context, c, c.selection.first)),
                      if (c.selection.length == 1 && !c.selection.first.isDir)
                        IconButton(tooltip: 'Save to phone', icon: const Icon(Icons.download_rounded), onPressed: () => _download(c.selection.first)),
                      IconButton(tooltip: 'Delete', icon: Icon(Icons.delete_outline_rounded, color: p.red), onPressed: () => _deleteEntries(context, c, c.selection)),
                    ]),
                  )
                : null,
            ),
            body: Column(children: [
              if (busy != null) ...[
                const LinearProgressIndicator(minHeight: 2),
                Padding(padding: const EdgeInsets.all(8), child: Text(busy!, style: TextStyle(color: p.dim, fontSize: 13))),
              ],
              Expanded(child: body),
            ]),
          ),
        );
      },
    );
  }
}

// =================================================================================================
// SFTP: the phone and the server, side by side or one above the other, with transfers.
// =================================================================================================

class SftpPage extends StatefulWidget {
  final Host host;
  const SftpPage({super.key, required this.host});

  @override
  State<SftpPage> createState() => _SftpPageState();
}

class _SftpPageState extends State<SftpPage> {
  final link = _Link();
  final local = PaneController(LocalFs(), 'Phone');
  PaneController? remote;
  Transfers? transfers;
  String? error;
  bool localActive = false;
  double split = 0.5;
  bool showJobs = false;

  @override
  void initState() {
    super.initState();
    local.start();
    _connect();
  }

  @override
  void dispose() {
    local.dispose();
    remote?.dispose();
    transfers?.dispose();
    link.close();
    super.dispose();
  }

  Future<void> _connect() async {
    setState(() => error = null);
    try {
      final sftp = await link.open(AppScope.read(context), widget.host);
      final r = PaneController(RemoteFs(sftp), widget.host.displayLabel);
      await r.start();
      if (!mounted) return;
      final t = Transfers(r.fs as RemoteFs, local.fs as LocalFs)..onFinished = _finished;
      setState(() {
        remote = r;
        transfers = t;
      });
    } catch (e) {
      if (mounted) setState(() => error = describeError(e));
    }
  }

  void _finished(TransferJob j) {
    if (!mounted) return;
    final target = j.upload ? remote : local;
    if (target != null && target.path == j.targetDir) target.refresh().catchError((_) {});
    if (j.state == JobState.failed) toast(context, '${j.upload ? 'Upload' : 'Download'} failed: ${j.error}');
    if (j.state == JobState.done) toast(context, '${j.upload ? 'Uploaded' : 'Downloaded'} ${j.label}');
  }

  PaneController? get active => localActive ? local : remote;

  void _activate(bool isLocal) {
    if (localActive == isLocal) return;
    setState(() => localActive = isLocal);
    (isLocal ? remote : local)?.clearSelection();
  }

  /// Sends the active pane's selection to the folder open in the other pane.
  Future<void> _transfer() async {
    final from = active, to = localActive ? remote : local;
    final t = transfers;
    if (from == null || to == null || t == null) return;
    final items = from.selection;
    if (items.isEmpty) return;
    if (to.path.isEmpty || to.error != null || to.loading) return;
    final dir = to.path;
    final replacements = items.where((e) => to.entries.any((x) => x.name == e.name)).map((e) => e.name).toSet();
    final clash = replacements.length;
    if (clash > 0) {
      final ok = await confirm(
        context,
        title: clash == 1 ? 'Replace 1 item?' : 'Replace $clash items?',
        body: 'Something with the same name is already in ${to.path}. Files there are overwritten; folders are merged.',
        action: 'Replace',
      );
      if (!ok || !mounted) return;
    }
    final label = items.length == 1 ? items.first.name : '${items.length} items';
    t.add(TransferJob(upload: localActive, label: label, targetDir: dir, replacements: replacements), items);
    from.clearSelection();
    setState(() => showJobs = true);
  }

  String get _layout => AppScope.read(context).settings.sftpLayout;

  void _setLayout(String v) {
    final s = AppScope.read(context);
    s.settings.sftpLayout = v;
    s.changed();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final s = AppScope.of(context);
    final size = MediaQuery.sizeOf(context);
    final layout = s.settings.sftpLayout;
    final side = layout == 'side' || (layout == 'auto' && size.width > size.height);
    final r = remote;

    return ListenableBuilder(
      listenable: Listenable.merge([local, ?r, ?transfers]),
      builder: (context, _) {
        final a = active;
        final selecting = a?.selecting ?? false;
        return PopScope(
          canPop: !local.selecting && !(r?.selecting ?? false),
          onPopInvokedWithResult: (did, _) {
            if (did) return;
            local.clearSelection();
            r?.clearSelection();
          },
          child: Scaffold(
            appBar: AppBar(
              titleSpacing: 0,
              leading: IconButton(tooltip: 'Close', icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.of(context).pop()),
              title: _title(context, widget.host, 'SFTP · phone ⇄ server'),
              actions: [
                IconButton(
                  tooltip: side ? 'Stack top and bottom' : 'Side by side',
                  icon: SwapIcon(side ? Icons.view_agenda_outlined : Icons.view_column_outlined),
                  onPressed: () => _setLayout(side ? 'stack' : 'side'),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) {
                    switch (v) {
                      case 'auto':
                        _setLayout('auto');
                      case 'files':
                        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => FileManagerPage(host: widget.host)));
                      case 'jobs':
                        setState(() => showJobs = !showJobs);
                    }
                  },
                  itemBuilder: (_) => [
                    CheckedPopupMenuItem(value: 'auto', checked: _layout == 'auto', child: const Text('Layout follows rotation')),
                    PopupMenuItem(value: 'jobs', child: Text(showJobs ? 'Hide transfers' : 'Show transfers')),
                    const PopupMenuItem(value: 'files', child: Text('Server-only file manager')),
                  ],
                ),
              ],
            ),
            bottomNavigationBar: SafeArea(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Reveal(child: transfers != null && transfers!.jobs.isNotEmpty
                    ? ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: size.height / 3),
                        child: SingleChildScrollView(child: _jobsBar(p, transfers!)),
                      )
                    : null),
                Reveal(child: a != null && selecting ? _selectionBar(p, a) : null),
              ]),
            ),
            body: _panes(p, side, r),
          ),
        );
      },
    );
  }

  Widget _panes(Pal p, bool side, PaneController? r) {
    final localPane = FilePane(c: local, compact: side, active: localActive, onActivate: () => _activate(true), onFileTap: local.toggle);
    final remotePane = r == null
        ? Container(color: p.content, child: _connecting(context, error, _connect))
        : FilePane(
            c: r,
            compact: side,
            active: !localActive,
            onActivate: () => _activate(false),
            onFileTap: r.toggle,
          );
    return LayoutBuilder(builder: (context, box) {
      const grip = 14.0;
      final minimum = side ? 148.0 : 120.0;
      final available = side ? box.maxWidth : box.maxHeight;
      final extent = max(available, minimum * 2 + grip);
      final first = ((extent - grip) * split).clamp(minimum, extent - grip - minimum);
      final handle = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: () => setState(() => split = 0.5),
        onHorizontalDragUpdate: side ? (d) => setState(() => split = ((first + d.delta.dx) / (extent - grip)).clamp(0.15, 0.85)) : null,
        onVerticalDragUpdate: side ? null : (d) => setState(() => split = ((first + d.delta.dy) / (extent - grip)).clamp(0.15, 0.85)),
        child: Container(
          width: side ? grip : double.infinity,
          height: side ? double.infinity : grip,
          color: p.window,
          alignment: Alignment.center,
          child: Container(
            width: side ? 3 : 36,
            height: side ? 36 : 3,
            decoration: BoxDecoration(color: p.borderHi, borderRadius: BorderRadius.circular(2)),
          ),
        ),
      );
      final children = [SizedBox(width: side ? first : null, height: side ? null : first, child: localPane), handle, Expanded(child: remotePane)];
      final panes = side ? Row(children: children) : Column(children: children);
      if (extent == available) return panes;
      return SingleChildScrollView(
        scrollDirection: side ? Axis.horizontal : Axis.vertical,
        child: SizedBox(width: side ? extent : null, height: side ? null : extent, child: panes),
      );
    });
  }

  Widget _selectionBar(Pal p, PaneController a) {
    final items = a.selection;
    final one = items.length == 1 ? items.first : null;
    final up = localActive;
    final target = up ? remote : local;
    final send = target != null && target.path.isNotEmpty && target.error == null && !target.loading ? _transfer : null;
    final icon = up ? Icons.upload_rounded : Icons.download_rounded;
    final label = up ? 'Upload' : 'Download';
    return _SelectionBar(c: a, actions: [
      if (one != null) IconButton(tooltip: 'Rename', icon: const Icon(Icons.drive_file_rename_outline_rounded), onPressed: () => _renameEntry(context, a, one)),
      if (one != null && !up && !one.isDir && one.size < 2 * 1024 * 1024)
        IconButton(
          tooltip: 'Edit',
          icon: const Icon(Icons.edit_note_rounded),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => RemoteEditor(sftp: link.sftp!, path: one.path))),
        ),
      IconButton(tooltip: 'Delete', icon: Icon(Icons.delete_outline_rounded, color: p.red), onPressed: () => _deleteEntries(context, a, items)),
      const SizedBox(width: 4),
      if (MediaQuery.sizeOf(context).width < 420 || MediaQuery.textScalerOf(context).scale(14) > 18)
        IconButton.filled(onPressed: send, tooltip: label, icon: Icon(icon))
      else
        FilledButton.icon(onPressed: send, icon: Icon(icon, size: 18), label: Text(label)),
    ]);
  }

  Widget _jobsBar(Pal p, Transfers t) {
    final cur = t.current;
    final list = t.jobs.reversed.take(showJobs ? 6 : 1).toList();
    return Container(
      decoration: BoxDecoration(color: p.window, border: Border(top: BorderSide(color: p.border))),
      child: AnimatedSize(
        duration: Motion.medium,
        curve: Motion.curve,
        alignment: Alignment.bottomCenter,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
        InkWell(
          onTap: () => setState(() => showJobs = !showJobs),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 4, 0),
            child: Row(children: [
              Text(cur != null ? 'TRANSFERRING${t.pending > 1 ? ' · ${t.pending - 1} WAITING' : ''}' : 'TRANSFERS',
                  style: TextStyle(fontSize: 11, letterSpacing: 0.8, fontWeight: FontWeight.w600, color: p.faint)),
              const Spacer(),
              if (cur == null) TextButton(onPressed: t.clearFinished, child: const Text('Clear')),
              AnimatedRotation(turns: showJobs ? 0.5 : 0, duration: Motion.medium, curve: Motion.curve, child: Icon(Icons.expand_less_rounded, size: 20, color: p.faint)),
              const SizedBox(width: 8),
            ]),
          ),
        ),
        for (final j in list) _jobRow(p, t, j),
        const SizedBox(height: 4),
      ]),
      ),
    );
  }

  Widget _jobRow(Pal p, Transfers t, TransferJob j) {
    final (icon, color) = switch (j.state) {
      JobState.done => (Icons.check_circle_rounded, p.green),
      JobState.failed => (Icons.error_rounded, p.red),
      JobState.cancelled => (Icons.cancel_rounded, p.faint),
      _ => (j.upload ? Icons.upload_rounded : Icons.download_rounded, p.accent),
    };
    final sizes = j.total > 0 ? '${bytesText(j.done)} / ${bytesText(j.total)}' : '';
    final sub = switch (j.state) {
      JobState.running => [if (j.current.isNotEmpty) j.current, sizes].where((x) => x.isNotEmpty).join('  ·  '),
      JobState.failed => j.error ?? 'Failed',
      JobState.queued => 'Waiting',
      JobState.cancelled => 'Cancelled',
      JobState.done => '${j.files} file${j.files == 1 ? '' : 's'} · ${bytesText(j.total)} → ${j.targetDir}',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
      child: Row(children: [
        SwapIcon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${j.upload ? 'Upload' : 'Download'} ${j.label}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: p.text)),
            if (j.state == JobState.running) ...[
              const SizedBox(height: 4),
              if (j.progress case final progress?)
                TweenAnimationBuilder<double>(
                  tween: Tween(end: progress),
                  duration: Motion.medium,
                  curve: Motion.curve,
                  builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 3, borderRadius: BorderRadius.circular(2)),
                )
              else
                const LinearProgressIndicator(minHeight: 3),
              const SizedBox(height: 3),
            ],
            Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: j.state == JobState.failed ? p.red : p.faint)),
          ]),
        ),
        if (j.active) IconButton(visualDensity: VisualDensity.compact, tooltip: 'Cancel', icon: const Icon(Icons.close_rounded, size: 18), onPressed: () => t.cancel(j)),
      ]),
    );
  }
}

class RemoteEditor extends StatefulWidget {
  final SftpClient sftp;
  final String path;
  const RemoteEditor({super.key, required this.sftp, required this.path});

  @override
  State<RemoteEditor> createState() => _RemoteEditorState();
}

class _RemoteEditorState extends State<RemoteEditor> {
  final c = TextEditingController();
  String original = '';
  bool hasBom = false;
  bool loading = true;
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final f = await widget.sftp.open(widget.path);
      final Uint8List bytes;
      try {
        bytes = await f.readBytes();
      } finally {
        await f.close();
      }
      if (!mounted) return;
      if (bytes.contains(0)) {
        error = 'This looks like a binary file.';
      } else {
        hasBom = bytes.length >= 3 && bytes[0] == 0xef && bytes[1] == 0xbb && bytes[2] == 0xbf;
        original = utf8.decode(bytes);
        c.text = original;
      }
    } on FormatException {
      error = 'Only UTF-8 text files can be edited.';
    } catch (e) {
      error = describeError(e);
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _save() async {
    final name = widget.path.split('/').last;
    final ok = await confirm(
      context,
      title: 'Save “$name” on the server?',
      body: 'The file on the server is overwritten with what you see here. This cannot be undone.',
      action: 'Overwrite',
    );
    if (!ok || !mounted) return;
    final snapshot = c.text;
    setState(() => saving = true);
    try {
      final f = await widget.sftp.open(widget.path, mode: SftpFileOpenMode.write | SftpFileOpenMode.truncate | SftpFileOpenMode.create);
      try {
        await f.writeBytes(utf8.encode(hasBom ? '\uFEFF$snapshot' : snapshot));
      } finally {
        await f.close();
      }
      original = snapshot;
      if (mounted && c.text == snapshot) toast(context, 'Saved');
    } catch (e) {
      if (mounted) toast(context, 'Not saved: ${describeError(e)}');
    }
    if (mounted) setState(() => saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final s = AppScope.of(context);
    final dirty = c.text != original;
    final name = widget.path.split('/').last;
    return PopScope(
      canPop: !dirty && !saving,
      onPopInvokedWithResult: (did, _) async {
        if (did || saving) return;
        if (await confirmDiscard(context)) {
          original = c.text;
          if (context.mounted) Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          title: Text('$name${dirty ? ' •' : ''}', style: const TextStyle(fontFamily: 'SpaceGrotesk', fontSize: 17, fontWeight: FontWeight.w600)),
          actions: [
            if (error == null && !loading)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 36)),
                  onPressed: dirty && !saving ? _save : null,
                  child: Text(saving ? 'Saving…' : 'Save'),
                ),
              ),
          ],
        ),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : error != null
                ? EmptyState(icon: Icons.block_rounded, title: 'Cannot edit', body: error!)
                : Container(
                    color: p.window,
                    child: TextField(
                      controller: c,
                      onChanged: (_) => setState(() {}),
                      expands: true,
                      maxLines: null,
                      autocorrect: false,
                      enableSuggestions: false,
                      keyboardType: TextInputType.multiline,
                      textAlignVertical: TextAlignVertical.top,
                      style: TextStyle(fontFamily: 'CascadiaMono', fontSize: s.settings.fontSize, height: 1.35, color: p.text),
                      decoration: const InputDecoration(filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, contentPadding: EdgeInsets.all(12)),
                    ),
                  ),
      ),
    );
  }
}


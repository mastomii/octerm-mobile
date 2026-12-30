import 'package:flutter/material.dart';

import '../files/fs.dart';
import '../ssh/session.dart' show describeError;
import '../theme.dart';
import 'dialogs.dart';
import 'widgets.dart';
import 'motion.dart';

/// State of one file list: where it is, what it shows, what is selected.
class PaneController extends ChangeNotifier {
  final Fs fs;
  final String title;
  String path = '';
  List<FsEntry> entries = [];
  final selected = <String>{};
  bool loading = false;
  String? error;
  bool showHidden = false;

  /// For the phone pane on Android: false while only Octerm's own folder can be read.
  bool fullAccess = true;

  /// Whether asking can widen it (Android 10 and older); later versions use the system pickers.
  bool canAsk = false;

  PaneController(this.fs, this.title);

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  List<FsEntry> get visible => entries.where((e) => showHidden || !e.name.startsWith('.')).toList();
  List<FsEntry> get selection => entries.where((e) => selected.contains(e.path)).toList();
  bool get selecting => selected.isNotEmpty;

  Future<void> start() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      if (fs is LocalFs) {
        fullAccess = await LocalFs.hasFullAccess();
        canAsk = await LocalFs.canAskFullAccess();
      }
      await open(await fs.home());
    } catch (e) {
      loading = false;
      error = describeError(e);
      notifyListeners();
    }
  }

  Future<void> open(String dir) async {
    if (_disposed) return;
    loading = true;
    notifyListeners();
    try {
      final l = await fs.list(dir);
      if (dir != path) selected.clear();
      path = dir;
      entries = l;
      selected.removeWhere((p) => !l.any((e) => e.path == p));
      error = null;
    } catch (e) {
      // A failed navigation keeps the current folder. A failed refresh must
      // not present stale entries as valid targets for destructive actions.
      if (path.isEmpty || path == dir) {
        entries = [];
        selected.clear();
        error = describeError(e);
      }
      rethrow;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> refresh() => path.isEmpty ? start() : open(path);
  Future<void> up() => open(fs.parent(path));

  void toggle(FsEntry e) {
    selected.contains(e.path) ? selected.remove(e.path) : selected.add(e.path);
    notifyListeners();
  }

  void selectAll() {
    selected.addAll(visible.map((e) => e.path));
    notifyListeners();
  }

  void clearSelection() {
    if (selected.isEmpty) return;
    selected.clear();
    notifyListeners();
  }

  void toggleHidden() {
    showHidden = !showHidden;
    if (!showHidden) selected.removeAll(entries.where((e) => e.name.startsWith('.')).map((e) => e.path));
    notifyListeners();
  }
}

/// A file list with its own header (where, path, up, menu). Used once by the file manager and
/// twice, phone and server, by the SFTP screen.
class FilePane extends StatelessWidget {
  final PaneController c;
  final bool active;
  final bool compact;
  final VoidCallback? onActivate;

  /// A tap on a file (not a folder). Folders always open.
  final void Function(FsEntry e) onFileTap;
  final void Function(FsEntry e)? onLongPress;
  final List<PopupMenuEntry<String>> extraMenu;
  final void Function(String value)? onExtraMenu;

  const FilePane({super.key, required this.c, required this.onFileTap, this.active = true, this.compact = false, this.onActivate, this.onLongPress, this.extraMenu = const [], this.onExtraMenu});

  Future<void> _go(BuildContext context, String dir) async {
    try {
      await c.open(dir);
    } catch (e) {
      if (context.mounted) toast(context, 'Cannot open $dir: ${describeError(e)}');
    }
  }

  Future<void> _mkdir(BuildContext context) async {
    final name = await promptText(context, title: 'New folder', action: 'Create');
    if (name == null || name.trim().isEmpty) return;
    try {
      await c.fs.mkdir(c.fs.join(c.path, name.trim()));
      await c.refresh();
    } catch (e) {
      if (context.mounted) toast(context, describeError(e));
    }
  }

  Future<void> _allowAll(BuildContext context) async {
    final ok = await LocalFs.requestFullAccess();
    c.fullAccess = ok;
    if (ok) {
      final home = await c.fs.home();
      if (context.mounted) await _go(context, home);
    } else if (context.mounted) {
      toast(context, 'Without that permission only Octerm\'s own folder is available.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => LayoutBuilder(builder: (context, box) => _build(context, box.maxHeight)),
    );
  }

  Widget _build(BuildContext context, double height) {
    final p = Pal.of(context);
    final local = c.fs is LocalFs;
    final items = c.visible;
    return Listener(
      onPointerDown: (_) => onActivate?.call(),
      child: Container(
        decoration: BoxDecoration(
          color: p.content,
          border: Border.all(color: active && onActivate != null ? p.accent.withValues(alpha: 0.55) : Colors.transparent, width: 1.2),
        ),
        child: Column(
          children: [
            // Header: which side, the folder, up, menu.
            Container(
              color: p.window,
              padding: const EdgeInsets.fromLTRB(10, 4, 0, 4),
              child: Row(
                children: [
                  Icon(local ? Icons.smartphone_rounded : Icons.dns_rounded, size: 16, color: active ? p.accent : p.dim),
                  const SizedBox(width: 8),
                  Expanded(
                    child: InkWell(
                      onTap: () async {
                        final v = await promptText(context, title: 'Go to folder', initial: c.path, action: 'Open');
                        if (v != null && v.trim().isNotEmpty && context.mounted) await _go(context, v.trim());
                      },
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            c.title,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.text),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            c.path.isEmpty ? '…' : c.path,
                            style: TextStyle(fontFamily: 'CascadiaMono', fontSize: 11, color: p.dim),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Up',
                    icon: const Icon(Icons.arrow_upward_rounded, size: 19),
                    onPressed: c.path.isEmpty || c.path == '/' ? null : () => _go(context, c.fs.parent(c.path)),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'More',
                    icon: const Icon(Icons.more_vert_rounded, size: 19),
                    onSelected: (v) async {
                      switch (v) {
                        case 'refresh':
                          await c.refresh().catchError((_) {});
                        case 'home':
                          final home = await c.fs.home();
                          if (context.mounted) await _go(context, home);
                        case 'mkdir':
                          await _mkdir(context);
                        case 'hidden':
                          c.toggleHidden();
                        case 'all':
                          c.selectAll();
                        case 'storage':
                          await _go(context, LocalFs.androidRoot);
                        case 'downloads':
                          await _go(context, '${LocalFs.androidRoot}/Download');
                        case 'appdir':
                          final dir = await LocalFs.appFolder();
                          if (context.mounted) await _go(context, dir);
                        case 'allow':
                          await _allowAll(context);
                        default:
                          onExtraMenu?.call(v);
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'refresh', child: Text('Refresh')),
                      PopupMenuItem(value: 'home', child: Text(local ? 'Start folder' : 'Home folder')),
                      if (local && c.fullAccess) ...[const PopupMenuItem(value: 'downloads', child: Text('Downloads')), const PopupMenuItem(value: 'storage', child: Text('Phone storage'))],
                      if (local) const PopupMenuItem(value: 'appdir', child: Text('Octerm folder')),
                      if (local && !c.fullAccess && c.canAsk) const PopupMenuItem(value: 'allow', child: Text('Allow access to phone storage')),
                      PopupMenuItem(value: 'mkdir', enabled: c.path.isNotEmpty && c.error == null && !c.loading, child: const Text('New folder')),
                      const PopupMenuItem(value: 'all', child: Text('Select all')),
                      PopupMenuItem(value: 'hidden', child: Text(c.showHidden ? 'Hide hidden files' : 'Show hidden files')),
                      if (c.path.isNotEmpty && c.error == null && !c.loading) ...extraMenu,
                    ],
                  ),
                ],
              ),
            ),
            if (c.loading) const LinearProgressIndicator(minHeight: 2) else const SizedBox(height: 2),
            if (local && !c.fullAccess)
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: height / 4),
                child: SingleChildScrollView(child: Material(
                  color: p.accentSoft,
                  child: InkWell(
                    onTap: c.canAsk ? () => _allowAll(context) : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Row(
                        children: [
                          Icon(Icons.folder_open_rounded, size: 16, color: p.accent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              c.canAsk
                                  ? 'Showing Octerm\'s folder only. Tap to allow Downloads and the rest.'
                                  : 'Octerm\'s folder. For other files use Upload from phone, and Save to phone to keep one anywhere.',
                              style: TextStyle(fontSize: 12, color: p.text),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )),
              ),
            Expanded(
              child: c.error != null && c.entries.isEmpty
                  ? Center(child: SingleChildScrollView(child: EmptyState(
                      icon: Icons.error_outline_rounded,
                      title: 'Cannot open this folder',
                      body: c.error!,
                      action: OutlinedButton(onPressed: () => c.refresh().catchError((_) {}), child: const Text('Try again')),
                    )))
                  // A new folder cross-fades over the last one.
                  : FadeSwap(
                      id: c.path,
                      child: RefreshIndicator(
                        onRefresh: () => c.refresh().catchError((_) {}),
                        child: items.isEmpty && !c.loading
                            ? ListView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                                children: [
                                  Text(
                                    c.entries.isEmpty ? 'Empty folder' : 'All items are hidden',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: p.dim),
                                  ),
                                  Center(
                                    child: TextButton(
                                      onPressed: c.entries.isEmpty ? () => _mkdir(context) : c.toggleHidden,
                                      child: Text(c.entries.isEmpty ? 'New folder' : 'Show hidden files', textAlign: TextAlign.center),
                                    ),
                                  ),
                                ],
                              )
                            : ListView.builder(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.only(bottom: 12),
                                itemCount: items.length,
                                itemBuilder: (_, i) => _row(context, p, items[i]),
                              ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, Pal p, FsEntry e) {
    final sel = c.selected.contains(e.path);
    final icon = e.isDir ? Icons.folder_rounded : (e.isLink ? Icons.link_rounded : fileIcon(e.name));
    final color = e.isDir ? p.accent : (e.isLink ? p.blue : p.dim);
    final meta = [if (!e.isDir) bytesText(e.size), if (e.modifiedMs != null) ago(e.modifiedMs!)].join(' · ');
    return Material(
      color: sel ? p.accentSoft : Colors.transparent,
      child: InkWell(
        onTap: () {
          onActivate?.call();
          if (c.selecting) {
            c.toggle(e);
          } else if (e.isDir) {
            _go(context, e.path);
          } else {
            onFileTap(e);
          }
        },
        onLongPress: () {
          onActivate?.call();
          if (onLongPress != null && !c.selecting) {
            onLongPress!(e);
          } else {
            c.toggle(e);
          }
        },
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 12, vertical: compact ? 7 : 9),
          child: Row(
            children: [
              // The icon is also the checkbox.
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  onActivate?.call();
                  c.toggle(e);
                },
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: SwapIcon(sel ? Icons.check_circle_rounded : icon, color: sel ? p.accent : color, size: compact ? 20 : 24),
                ),
              ),
              SizedBox(width: compact ? 6 : 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: compact ? 13 : 14.5, color: p.text),
                    ),
                    if (meta.isNotEmpty)
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: compact ? 11 : 12, color: p.faint),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

IconData fileIcon(String name) {
  final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
  return switch (ext) {
    'png' || 'jpg' || 'jpeg' || 'gif' || 'webp' || 'svg' => Icons.image_outlined,
    'zip' || 'gz' || 'tgz' || 'tar' || 'xz' || 'bz2' || '7z' => Icons.archive_outlined,
    'sh' || 'py' || 'js' || 'ts' || 'go' || 'rs' || 'rb' || 'php' || 'java' || 'c' || 'h' || 'cpp' => Icons.code_rounded,
    'log' => Icons.receipt_long_outlined,
    'pdf' => Icons.picture_as_pdf_outlined,
    _ => Icons.insert_drive_file_outlined,
  };
}

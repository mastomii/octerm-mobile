import 'dart:async';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../background.dart';

/// One row in a file list, on the phone or on the server.
class FsEntry {
  final String name;
  final String path;
  final bool isDir;
  final bool isLink;
  final int size;
  final int? modifiedMs;
  final String mode; // e.g. drwxr-xr-x, empty when unknown

  const FsEntry({required this.name, required this.path, required this.isDir, this.isLink = false, this.size = 0, this.modifiedMs, this.mode = ''});
}

/// The few file operations both panes need. Paths always use '/'.
abstract class Fs {
  bool get isLocal;
  Future<String> home();
  Future<List<FsEntry>> list(String dir);
  Future<FsEntry?> stat(String path);
  Future<void> mkdir(String path);
  Future<void> rename(String from, String to);

  /// Deletes a file, or a folder with everything in it.
  Future<void> delete(FsEntry e);

  String join(String dir, String name) => dir == '/' ? '/$name' : (dir.endsWith('/') ? '$dir$name' : '$dir/$name');

  String parent(String path) {
    if (path == '/' || !path.contains('/')) return '/';
    final i = path.lastIndexOf('/');
    return i <= 0 ? '/' : path.substring(0, i);
  }

  static void sortEntries(List<FsEntry> l) => l.sort((a, b) {
    if (a.isDir != b.isDir) return a.isDir ? -1 : 1;
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
}

class RemoteFs extends Fs {
  final SftpClient sftp;
  RemoteFs(this.sftp);

  @override
  bool get isLocal => false;

  @override
  Future<String> home() => sftp.absolute('.');

  FsEntry _entry(String dir, SftpName n) => FsEntry(
    name: n.filename,
    path: join(dir, n.filename),
    isDir: n.attr.isDirectory,
    isLink: n.attr.isSymbolicLink,
    size: n.attr.size ?? 0,
    modifiedMs: n.attr.modifyTime == null ? null : n.attr.modifyTime! * 1000,
    mode: n.longname.split(RegExp(r'\s+')).first,
  );

  @override
  Future<List<FsEntry>> list(String dir) async {
    final raw = await sftp.listdir(dir);
    final out = <FsEntry>[];
    for (final n in raw) {
      if (n.filename == '.' || n.filename == '..') continue;
      var e = _entry(dir, n);
      // A link to a folder behaves like a folder.
      if (e.isLink) {
        try {
          final st = await sftp.stat(e.path);
          if (st.isDirectory) e = FsEntry(name: e.name, path: e.path, isDir: true, isLink: true, modifiedMs: e.modifiedMs, mode: e.mode);
        } catch (_) {}
      }
      out.add(e);
    }
    Fs.sortEntries(out);
    return out;
  }

  @override
  Future<FsEntry?> stat(String path) async {
    try {
      final a = await sftp.stat(path, followLink: false);
      return FsEntry(name: path.split('/').last, path: path, isDir: a.isDirectory, isLink: a.isSymbolicLink, size: a.size ?? 0, modifiedMs: a.modifyTime == null ? null : a.modifyTime! * 1000);
    } on SftpStatusError catch (e) {
      if (e.code != SftpStatusCode.noSuchFile) rethrow;
      return null;
    }
  }

  @override
  Future<void> mkdir(String path) => sftp.mkdir(path);

  Future<SftpFile> openUpload(String path, {required bool replace}) => sftp.open(
    path,
    mode: SftpFileOpenMode.create | SftpFileOpenMode.write | (replace ? SftpFileOpenMode.truncate : SftpFileOpenMode.exclusive),
  );

  @override
  Future<void> rename(String from, String to) async {
    if (await stat(to) != null) throw StateError('An item with that name already exists.');
    await sftp.rename(from, to);
  }

  @override
  Future<void> delete(FsEntry e) async {
    if (e.isDir && !e.isLink) {
      for (final c in await list(e.path)) {
        await delete(c);
      }
      await sftp.rmdir(e.path);
    } else {
      await sftp.remove(e.path);
    }
  }
}

/// The phone's own storage. On Android 10 and older this is shared storage when the user allows
/// it; from Android 11 on it is Octerm's own folder, because Google Play reserves "All files access"
/// for file managers: other files come in and go out through the system pickers instead (Upload
/// from phone, Save to phone). On iOS it is the app's Documents folder (visible in the Files app).
class LocalFs extends Fs {
  @override
  bool get isLocal => true;

  static const androidRoot = '/storage/emulated/0';

  /// Whether the storage permission can open shared storage here (Android 10 and older).
  static Future<bool> canAskFullAccess() async => Platform.isAndroid && await Background.sdk() <= 29;

  static Future<bool> hasFullAccess() async {
    if (!Platform.isAndroid) return true;
    return await canAskFullAccess() && await Permission.storage.isGranted;
  }

  /// Asks for the storage permission, where it still opens shared storage.
  static Future<bool> requestFullAccess() async {
    if (!Platform.isAndroid) return true;
    if (!await canAskFullAccess()) return false;
    return (await Permission.storage.request()).isGranted;
  }

  /// Octerm's own folder: always writable, no permission needed.
  static Future<String> appFolder() async {
    if (Platform.isAndroid) {
      final d = await getExternalStorageDirectory();
      if (d != null) return d.path;
    }
    return (await getApplicationDocumentsDirectory()).path;
  }

  @override
  Future<String> home() async {
    if (Platform.isAndroid && await hasFullAccess()) {
      final dl = Directory('$androidRoot/Download');
      return await dl.exists() ? dl.path : androidRoot;
    }
    return appFolder();
  }

  FsEntry _fromStat(String path, FileStat st, {bool link = false}) => FsEntry(
    name: path.split('/').last,
    path: path,
    isDir: st.type == FileSystemEntityType.directory,
    isLink: link,
    size: st.size,
    modifiedMs: st.modified.millisecondsSinceEpoch,
    mode: st.modeString(),
  );

  @override
  Future<List<FsEntry>> list(String dir) async {
    final out = <FsEntry>[];
    await for (final e in Directory(dir).list(followLinks: false)) {
      final link = e is Link;
      final st = await FileStat.stat(e.path); // follows links
      out.add(_fromStat(e.path, st, link: link));
    }
    Fs.sortEntries(out);
    return out;
  }

  @override
  Future<FsEntry?> stat(String path) async {
    final st = await FileStat.stat(path);
    if (st.type == FileSystemEntityType.notFound) return null;
    return _fromStat(path, st);
  }

  @override
  Future<void> mkdir(String path) => Directory(path).create();

  @override
  Future<void> rename(String from, String to) async {
    if (await FileSystemEntity.type(to, followLinks: false) != FileSystemEntityType.notFound) {
      throw StateError('An item with that name already exists.');
    }
    final t = await FileSystemEntity.type(from, followLinks: false);
    if (t == FileSystemEntityType.directory) {
      await Directory(from).rename(to);
    } else {
      await File(from).rename(to);
    }
  }

  @override
  Future<void> delete(FsEntry e) async {
    if (e.isDir && !e.isLink) {
      await Directory(e.path).delete(recursive: true);
    } else {
      await File(e.path).delete();
    }
  }
}

// --- transfers ---------------------------------------------------------------------------------

enum JobState { queued, running, done, failed, cancelled }

/// One upload or download of one or more files/folders.
class TransferJob {
  final bool upload;
  final String label;
  final String targetDir;
  final Set<String> replacements;
  JobState state = JobState.queued;
  int total = 0;
  int done = 0;
  int files = 0;
  String current = '';
  String? error;
  bool _cancel = false;
  SftpFileWriter? _writer;

  TransferJob({required this.upload, required this.label, required this.targetDir, this.replacements = const {}});

  double? get progress => total <= 0 ? null : (done / total).clamp(0, 1).toDouble();
  bool get active => state == JobState.queued || state == JobState.running;
}

class _Op {
  final FsEntry src;
  final String dst;
  final bool replace;
  _Op(this.src, this.dst, this.replace);
}

/// Runs transfers one at a time between the phone and the server.
class Transfers extends ChangeNotifier {
  final RemoteFs remote;
  final LocalFs local;
  final jobs = <TransferJob>[];
  bool _running = false;
  bool _disposed = false;

  /// Called when a job finishes, so the page can refresh the pane it wrote to.
  void Function(TransferJob job)? onFinished;

  Transfers(this.remote, this.local);

  @override
  void dispose() {
    _disposed = true;
    onFinished = null;
    _queue.clear();
    for (final job in jobs.where((j) => j.active)) {
      job._cancel = true;
      job.state = JobState.cancelled;
      unawaited(job._writer?.abort());
    }
    super.dispose();
  }

  TransferJob? get current => jobs.where((j) => j.state == JobState.running).firstOrNull;
  int get pending => jobs.where((j) => j.active).length;

  void add(TransferJob job, List<FsEntry> items) {
    jobs.add(job);
    _queue.add((job, items));
    notifyListeners();
    _pump();
  }

  void cancel(TransferJob job) {
    job._cancel = true;
    unawaited(job._writer?.abort());
    if (job.state == JobState.queued) job.state = JobState.cancelled;
    notifyListeners();
  }

  void clearFinished() {
    jobs.removeWhere((j) => !j.active);
    notifyListeners();
  }

  final _queue = <(TransferJob, List<FsEntry>)>[];

  Future<void> _pump() async {
    if (_running) return;
    _running = true;
    while (_queue.isNotEmpty) {
      final (job, items) = _queue.removeAt(0);
      if (job.state == JobState.cancelled) continue;
      job.state = JobState.running;
      notifyListeners();
      try {
        final ops = <_Op>[];
        for (final e in items) {
          if (job._cancel) break;
          await _plan(job, e, remote.join(job.targetDir, e.name), ops, job.replacements.contains(e.name), {});
        }
        if (_disposed) return;
        job.total = ops.fold(0, (s, o) => s + (o.src.isDir ? 0 : o.src.size));
        notifyListeners();
        for (final o in ops) {
          if (job._cancel) break;
          await _run(job, o);
        }
        job.state = job._cancel ? JobState.cancelled : JobState.done;
      } catch (e) {
        job.state = job._cancel ? JobState.cancelled : JobState.failed;
        job.error = e is SftpStatusError ? e.message : (e is FileSystemException ? (e.osError?.message ?? e.message) : '$e');
      }
      if (_disposed) return;
      notifyListeners();
      onFinished?.call(job);
    }
    _running = false;
  }

  Fs _src(TransferJob j) => j.upload ? local : remote;

  /// Lists every folder (first) and file to copy, so the total size is known before starting.
  Future<void> _plan(TransferJob job, FsEntry e, String dst, List<_Op> ops, bool replace, Set<String> links) async {
    ops.add(_Op(e, dst, replace));
    if (!e.isDir) {
      job.files++;
      return;
    }
    // Resolve only directory links, and allow siblings to point to the same folder.
    String? target;
    if (e.isLink) {
      target = job.upload ? await Directory(e.path).resolveSymbolicLinks() : await remote.sftp.absolute(e.path);
      if (!links.add(target)) throw StateError('Circular folder link: ${e.path}');
    }
    for (final c in await _src(job).list(e.path)) {
      if (job._cancel) return;
      await _plan(job, c, remote.join(dst, c.name), ops, replace, links);
    }
    if (target != null) links.remove(target);
  }

  Future<void> _run(TransferJob job, _Op o) async {
    job.current = o.src.name;
    notifyListeners();
    final base = job.done;
    var last = DateTime.now();
    void progress(int n) {
      if (job._cancel) throw StateError('Cancelled');
      job.done = base + n;
      final now = DateTime.now();
      if (now.difference(last).inMilliseconds > 120) {
        last = now;
        notifyListeners();
      }
    }

    if (job.upload) {
      if (o.src.isDir) {
        if (await remote.stat(o.dst) == null) await remote.mkdir(o.dst);
        return;
      }
      final f = await remote.openUpload(o.dst, replace: o.replace);
      try {
        if (job._cancel) return;
        final w = f.write(File(o.src.path).openRead().map(Uint8List.fromList), onProgress: progress);
        job._writer = w;
        await w.done;
      } finally {
        job._writer = null;
        await f.close();
      }
    } else {
      if (o.src.isDir) {
        await Directory(o.dst).create(recursive: true);
        return;
      }
      // Keep staging on the same volume without taking a user-owned filename.
      final temp = await File(o.dst).parent.createTemp('.octerm-');
      try {
        final part = File('${temp.path}/part');
        final sink = part.openWrite();
        try {
          await remote.sftp.download(o.src.path, sink, onProgress: progress);
        } finally {
          await sink.close();
        }
        if (job._cancel) return;
        if (!o.replace && await FileSystemEntity.type(o.dst, followLinks: false) != FileSystemEntityType.notFound) {
          throw StateError('An item with that name already exists.');
        }
        await part.rename(o.dst);
      } finally {
        await temp.delete(recursive: true);
      }
    }
    if (job._cancel) return;
    job.done = base + o.src.size;
    notifyListeners();
  }
}

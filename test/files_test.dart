import 'dart:async';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/files/fs.dart';

class _File extends Fake implements SftpFile {}

class _Folders extends LocalFs {
  final listing = Completer<List<FsEntry>>();
  int calls = 0;
  @override
  Future<List<FsEntry>> list(String dir) {
    calls++;
    return listing.future;
  }
}

class _Server extends Fake implements SftpClient {
  @override
  Future<String> absolute(String path) async => '/folder';

  String? renamed;
  late SftpFileOpenMode mode;

  @override
  Future<int> download(String path, StreamSink<List<int>> destination, {
    int? length, int offset = 0, void Function(int)? onProgress, int chunkSize = 65536,
    int maxPendingRequests = 128, bool closeDestination = false,
  }) async {
    destination.add([1, 2]);
    if (path == '/broken') throw StateError('interrupted');
    return 2;
  }

  @override
  Future<SftpFile> open(String path, {SftpFileOpenMode mode = SftpFileOpenMode.read}) async {
    this.mode = mode;
    return _File();
  }

  @override
  Future<SftpFileAttrs> stat(String path, {bool followLink = true}) async {
    expect(followLink, isFalse);
    if (path == '/taken') return SftpFileAttrs();
    if (path == '/private') throw SftpStatusError(SftpStatusCode.permissionDenied, 'Denied');
    throw SftpStatusError(SftpStatusCode.noSuchFile, 'Missing');
  }

  @override
  Future<void> rename(String oldPath, String newPath) async => renamed = newPath;
}

class _LinkedFolders extends RemoteFs {
  _LinkedFolders() : super(_Server());

  @override
  Future<List<FsEntry>> list(String dir) async => [
    FsEntry(name: 'again', path: '$dir/again', isDir: true, isLink: true),
  ];
}

void main() {
  test('circular folder links fail before writing partial directories', () async {
    final transfers = Transfers(_LinkedFolders(), LocalFs());
    addTearDown(transfers.dispose);
    final finished = Completer<TransferJob>();
    transfers.onFinished = finished.complete;
    final job = TransferJob(upload: false, label: 'folder', targetDir: '/');
    transfers.add(job, [const FsEntry(name: 'folder', path: '/folder', isDir: true)]);
    expect((await finished.future).state, JobState.failed);
    expect(job.error, contains('Circular folder link'));
  });

  for (final dispose in [true, false]) {
    test('${dispose ? "disposing" : "cancelling"} stops recursive transfer planning', () async {
      final local = _Folders();
      final transfers = Transfers(RemoteFs(_Server()), local);
      final job = TransferJob(upload: true, label: 'folder', targetDir: '/');
      transfers.add(job, [const FsEntry(name: 'folder', path: '/folder', isDir: true)]);
      if (dispose) {
        transfers.dispose();
      } else {
        transfers.cancel(job);
        addTearDown(transfers.dispose);
      }
      local.listing.complete([const FsEntry(name: 'nested', path: '/folder/nested', isDir: true)]);
      await Future<void>.delayed(Duration.zero);
      expect(local.calls, 1);
      expect(job.state, JobState.cancelled);
    });
  }

  test('downloads leave unrelated partial files and unapproved destinations intact', () async {
    final dir = await Directory.systemTemp.createTemp('octerm-download');
    addTearDown(() => dir.delete(recursive: true));
    final other = await File('${dir.path}/file.octerm-part').writeAsString('keep');
    final transfers = Transfers(RemoteFs(_Server()), LocalFs());
    addTearDown(transfers.dispose);
    Future<JobState> download(String path) async {
      final finished = Completer<TransferJob>();
      transfers.onFinished = finished.complete;
      transfers.add(TransferJob(upload: false, label: 'file', targetDir: dir.path), [
        FsEntry(name: 'file', path: path, isDir: false, size: 2),
      ]);
      return (await finished.future).state;
    }
    expect(await download('/broken'), JobState.failed);
    expect(await download('/ok'), JobState.done);
    final file = File('${dir.path}/file');
    expect(await file.readAsBytes(), [1, 2]);
    await file.writeAsString('updated');
    expect(await download('/ok'), JobState.failed);
    expect(await file.readAsString(), 'updated');
    expect(await other.readAsString(), 'keep');
    expect(await dir.list().length, 2);
  });

  test('uploads can truncate only when replacement was approved', () async {
    final server = _Server();
    final fs = RemoteFs(server);
    await fs.openUpload('/taken', replace: false);
    expect(server.mode.flag & SftpFileOpenMode.truncate.flag, 0);
    expect(server.mode.flag & SftpFileOpenMode.exclusive.flag, isNonZero);
    await fs.openUpload('/taken', replace: true);
    expect(server.mode.flag & SftpFileOpenMode.truncate.flag, isNonZero);
  });

  test('rename preserves both local files on collision', () async {
    final dir = await Directory.systemTemp.createTemp('octerm-rename');
    addTearDown(() => dir.delete(recursive: true));
    final from = await File('${dir.path}/from').writeAsString('one');
    final taken = await File('${dir.path}/taken').writeAsString('two');
    await expectLater(LocalFs().rename(from.path, taken.path), throwsStateError);
    expect(await from.readAsString(), 'one');
    expect(await taken.readAsString(), 'two');
    await LocalFs().rename(from.path, '${dir.path}/free');
    expect(await File('${dir.path}/free').readAsString(), 'one');
  });

  test('server rename requires a confirmed missing destination', () async {
    final server = _Server();
    final fs = RemoteFs(server);
    await expectLater(fs.rename('/from', '/taken'), throwsStateError);
    await expectLater(fs.rename('/from', '/private'), throwsA(isA<SftpStatusError>()));
    expect(server.renamed, isNull);
    await fs.rename('/from', '/free');
    expect(server.renamed, '/free');
  });
}

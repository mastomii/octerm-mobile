import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/files/fs.dart';

class _File extends Fake implements SftpFile {}

class _Server extends Fake implements SftpClient {
  String? renamed;
  late SftpFileOpenMode mode;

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

void main() {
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

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/app_state.dart';
import 'package:octerm_mobile/model.dart';
import 'package:octerm_mobile/store.dart';
import 'package:octerm_mobile/sync/sync.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory dir;
  late File file;
  late AppState state;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('octerm-store-');
    file = File('${dir.path}/octerm.db');
    messenger.setMockMethodCallHandler(paths, (_) async => dir.path);
    FlutterSecureStorage.setMockInitialValues({});
    state = AppState();
  });

  tearDown(() async {
    state.dispose();
    messenger.setMockMethodCallHandler(paths, null);
    await dir.delete(recursive: true);
  });

  test('a new install opens with an empty database', () async {
    await state.load();
    expect(state.loaded, isTrue);
    expect(state.db.hosts, isEmpty);
  });

  test('overlapping saves wait for the newest database, including a reset', () async {
    final store = Store();
    await store.open();
    final first = store.save(Db()..hosts.add(Host(id: 'old')));
    final second = store.save(Db()..hosts.add(Host(id: 'new')));
    await store.save(Db());
    expect((await Store().open())!.hosts, isEmpty);
    await Future.wait([first, second]);
    expect((await Store().open())!.hosts, isEmpty);
  });

  test('a failed write does not block subsequent saves', () async {
    final store = Store();
    await store.open();
    final blocker = await Directory('${file.path}.tmp').create();
    await expectLater(store.save(Db()), throwsA(isA<FileSystemException>()));
    await blocker.delete();
    await store.save(Db()..hosts.add(Host(id: 'new')));
    expect((await Store().open())!.hosts.single.id, 'new');
  });

  test('read failure preserves the original file and allows retry', () async {
    final store = Store();
    await store.open();
    await store.save(Db()..hosts.add(Host(id: 'h1')));
    final original = await file.readAsBytes();
    await file.writeAsBytes([1, 2, 3]);
    await state.load();
    expect(state.loadFailed, isTrue);
    expect(state.loaded, isFalse);
    expect(await file.readAsBytes(), [1, 2, 3]);
    await file.writeAsBytes(original);
    await state.load();
    expect(state.loadFailed, isFalse);
    expect(state.db.hosts.single.id, 'h1');
  });

  test('an existing database never gets a replacement key', () async {
    await file.writeAsBytes([1]);
    await state.load();
    expect(state.loadFailed, isTrue);
    expect(await const FlutterSecureStorage().readAll(), isEmpty);
  });

  test('a missing database cannot sync deletions from an existing checkpoint', () async {
    final store = Store();
    await store.open();
    final checkpoint = SyncState(url: 'https://example.invalid', deviceId: 'd1', deviceName: 'phone', token: 'x', key: Uint8List(32));
    checkpoint.hashes['host/h1'] = 'previous';
    await store.writeSync(checkpoint.toJson());
    await state.load();
    expect(state.loadFailed, isTrue);
    expect(state.sync, isNull);
    checkpoint.hashes.clear();
    await store.writeSync(checkpoint.toJson());
    await state.load();
    expect(state.loaded, isTrue);
    expect(state.sync?.deviceId, 'd1');
  });
}

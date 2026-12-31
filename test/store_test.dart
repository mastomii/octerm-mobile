import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/app_state.dart';
import 'package:octerm_mobile/model.dart';
import 'package:octerm_mobile/store.dart';
import 'package:octerm_mobile/sync/crypto.dart';
import 'package:octerm_mobile/sync/sync.dart';

class _Worker extends Worker {
  _Worker(this.response) : super('https://example.invalid', 'token');
  final Future<Map> response;

  @override
  Future<Map> get(String path) {
    if (path == '/v1/ping') return Future.value({'app': 'octerm-sync', 'version': 5});
    if (!pullStarted.isCompleted) pullStarted.complete();
    return response;
  }

  final pullStarted = Completer<void>();
}

class _Checkpoint extends SyncState {
  @override
  final Worker worker;
  _Checkpoint(this.worker) : super(url: worker.base, deviceId: 'd1', deviceName: 'phone', token: worker.token, key: Uint8List(32));
}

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

  test('a failed database save leaves the checkpoint unchanged until retry persists the pull', () async {
    await state.load();
    final host = Host(id: 'h1', address: 'host');
    final blob = await SyncCrypto.seal(Uint8List(32), 'host/h1', utf8.encode(jsonEncode(host.toJson())));
    final st = _Checkpoint(_Worker(Future.value({
      'rev': 1,
      'items': [
        {'id': 'h1', 'kind': 'host', 'blob': blob},
      ],
    })));
    state.sync = st;
    final store = Store();
    await store.open();
    final blocker = await Directory('${file.path}.tmp').create();
    await state.syncNow();
    expect(state.syncError, isNotEmpty);
    expect(st.cursor, 0);
    expect(st.hashes, isEmpty);
    expect(await store.readSync(), isNull);
    await blocker.delete();
    await state.syncNow();
    expect(state.syncError, isEmpty);
    expect((await store.open())!.hosts.single.id, 'h1');
    expect((await store.readSync())!['cursor'], 1);
  });

  test('a malformed or mismatched pull cannot replace data or advance the checkpoint', () async {
    await state.load();
    final valid = await SyncCrypto.seal(Uint8List(32), 'host/h1', utf8.encode('{"id":"h1"}'));
    for (final payload in ['{', '{"id":"h3"}', '{"id":"h2","tags":1}', '{}']) {
      final invalid = await SyncCrypto.seal(Uint8List(32), 'host/h2', utf8.encode(payload));
      final st = _Checkpoint(_Worker(Future.value({
        'rev': 2,
        'items': [
          {'id': 'h1', 'kind': 'host', 'blob': valid},
          {'id': 'h2', 'kind': 'host', 'blob': invalid},
        ],
      })));
      state.sync = st;
      await state.syncNow();
      expect(state.syncError, contains('invalid data'));
      expect(st.cursor, 0);
      expect(st.hashes, isEmpty);
      expect(state.db.hosts, isEmpty);
    }
  });

  test('signing out during a checkpoint write leaves no sync file', () async {
    final store = Store();
    await store.open();
    await Future.wait([store.writeSync({'cursor': 1}), store.writeSync(null)]);
    expect(await File('${dir.path}/sync.db').exists(), isFalse);
  });

  test('a stale unauthorized response cannot sign out a newly paired device', () async {
    final response = Completer<Map>();
    final worker = _Worker(response.future);
    state.sync = _Checkpoint(worker);
    final pending = state.syncNow();
    await worker.pullStarted.future;
    final next = _Checkpoint(_Worker(Future.value({})));
    state.sync = next;
    response.completeError(SyncUnauthorized('removed'));
    await pending;
    expect(state.sync, same(next));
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

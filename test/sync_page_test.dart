import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/app_state.dart';
import 'package:octerm_mobile/main.dart' show AppScope;
import 'package:octerm_mobile/sync/sync.dart';
import 'package:octerm_mobile/ui/sync_page.dart';

class _State extends AppState {
  @override
  Future<void> turnSyncOn(SyncState st) async => sync = st;
}

class _DeviceWorker extends Worker {
  _DeviceWorker() : super('https://example.invalid', 't');
  bool fail = true;
  List<String> ids = [];
  int serverVersion = 5;

  @override
  Future<Map> get(String path) async {
    if (fail) throw SyncError('offline');
    return {
      'devices': [for (final id in ids) {'id': id, 'name': id}],
      if (serverVersion >= 5) 'master': 'id',
    };
  }

  @override
  Future<int> version() async => serverVersion;
}

class _Sync extends SyncState {
  @override
  final _DeviceWorker worker = _DeviceWorker();
  _Sync() : super(url: 'https://example.invalid', deviceId: 'id', deviceName: 'phone', token: 't', key: Uint8List(32));
}

void main() {
  testWidgets('main phone can open vault rotation without changing sync state', (t) async {
    final st = _Sync();
    st.worker..fail = false..serverVersion = 6..ids = ['id'];
    final state = _State()..sync = st;
    await t.pumpWidget(AppScope(state: state, child: MaterialApp(home: const SyncPage())));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Rotate vault key'));
    await t.tap(find.text('Rotate vault key'));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(state.sync, same(st));
    expect(st.epoch, 1);
  });
  testWidgets('device errors and empty results disable admin actions until a successful refresh', (t) async {
    final st = _Sync();
    final state = _State()..sync = st;
    void checkActions(bool enabled) {
      for (final label in ['Add a device', 'Make a new recovery key']) {
        final button = t.widget<OutlinedButton>(find.ancestor(of: find.text(label), matching: find.byWidgetPredicate((w) => w is OutlinedButton)));
        expect(button.onPressed != null, enabled);
      }
    }

    await t.pumpWidget(AppScope(state: state, child: MaterialApp(home: const SyncPage())));
    await t.pumpAndSettle();
    expect(find.text('Could not load devices.'), findsOneWidget);
    expect(state.syncError, isEmpty);
    checkActions(false);
    st.worker.fail = false;
    await t.tap(find.text('Retry'));
    await t.pumpAndSettle();
    expect(find.text('No devices listed.'), findsOneWidget);
    checkActions(false);
    st.worker.ids = ['id'];
    await t.tap(find.text('Refresh'));
    await t.pumpAndSettle();
    expect(find.text('id (this phone)'), findsOneWidget);
    checkActions(true);
    st.worker.fail = true;
    await state.loadDevices();
    await t.pumpAndSettle();
    checkActions(false);
    st.worker.fail = false;
    st.worker.serverVersion = 1;
    await t.tap(find.text('Retry'));
    await t.pumpAndSettle();
    checkActions(true);
  });

  for (final disposed in [false, true]) {
    testWidgets('cancelled restore ignores a result ${disposed ? "after disposal" : "during route exit"}', (t) async {
      final state = _State();
      final result = Completer<SyncState>();
      final nav = GlobalKey<NavigatorState>();
      await t.pumpWidget(AppScope(state: state, child: MaterialApp(navigatorKey: nav, home: const Scaffold())));
      nav.currentState!.push(MaterialPageRoute(builder: (_) => JoinPage(recover: true, restore: (_, _, _, {required main}) => result.future)));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).first, 'example');
      await t.ensureVisible(find.text('Restore'));
      await t.tap(find.text('Restore'));
      await t.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      nav.currentState!.pop();
      if (disposed) await t.pumpAndSettle();
      result.complete(SyncState(url: 'https://example.invalid', deviceId: 'id', deviceName: 'phone', token: 't', key: Uint8List(32)));
      await t.pumpAndSettle();
      expect(state.sync, isNull);
      expect(find.byType(JoinPage), findsNothing);
    });
  }
}

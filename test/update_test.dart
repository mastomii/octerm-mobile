import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/app_state.dart';
import 'package:octerm_mobile/lock.dart';
import 'package:octerm_mobile/main.dart';
import 'package:octerm_mobile/ui/home.dart';
import 'package:octerm_mobile/ui/lock_screen.dart';

void main() {
  const channel = MethodChannel('octerm/updates');
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  late AppLock lock;
  late AppState state;
  late int checks, opens;
  late FutureOr<int?> available;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    lock = AppLock();
    state = AppState();
    checks = opens = 0;
    available = 3;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'check') {
        checks++;
        return await available;
      }
      expect(call.method, 'open');
      opens++;
      return true;
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    lock.dispose();
    state.dispose();
  });

  Future<void> launch(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpWidget(AppScope(state: state, child: LockScope(lock: lock, child: const MaterialApp(home: HomeShell()))));
    await t.pumpAndSettle();
  }

  testWidgets('remembers dismissed updates across launches and opens Play only on request', (t) async {
    await launch(t);
    await t.tap(find.text('Not now'));
    await t.pumpAndSettle();
    await launch(t);
    expect(find.text('Open Google Play'), findsNothing);
    expect(opens, 0);
    available = 4;
    await launch(t);
    await t.tap(find.text('Open Google Play'));
    await t.pumpAndSettle();
    expect(opens, 1);
    await launch(t);
    expect(find.text('Open Google Play'), findsNothing);
    expect(checks, 4);
  });

  testWidgets('waits for unlock and stays silent without an update', (t) async {
    lock.locked = true;
    await launch(t);
    expect(checks, 0);
    available = null;
    await lock.turnOff();
    await t.pumpAndSettle();
    expect(checks, 1);
    expect(find.text('Open Google Play'), findsNothing);
  });

  testWidgets('a delayed check never covers another page or consumes the reminder', (t) async {
    final pending = Completer<int?>();
    available = pending.future;
    await launch(t);
    final nav = t.state<NavigatorState>(find.byType(Navigator));
    nav.push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
    await t.pumpAndSettle();
    pending.complete(3);
    await t.pumpAndSettle();
    expect(find.text('Open Google Play'), findsNothing);
    nav.pop();
    await t.pumpAndSettle();
    expect(find.text('Open Google Play'), findsOneWidget);
  });
}

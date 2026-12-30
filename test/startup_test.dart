import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/app_state.dart';
import 'package:octerm_mobile/lock.dart';
import 'package:octerm_mobile/main.dart' show OctermApp;
import 'package:octerm_mobile/ui/home.dart';
import 'package:octerm_mobile/version.dart';

void main() {
  testWidgets('startup follows loading, failure and readiness without a minimum delay', (t) async {
    final state = AppState();
    final lock = AppLock();
    await t.pumpWidget(OctermApp(state: state, lock: lock));
    expect(find.text('v$appVersion'), findsOneWidget);
    expect(find.byType(HomeShell), findsNothing);

    state.loadFailed = true;
    state.notifyListeners();
    await t.pump();
    expect(find.text('Could not open local data'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    state.loadFailed = false;
    state.notifyListeners();
    await t.pump();
    expect(find.text('v$appVersion'), findsOneWidget);
    state.loaded = true;
    state.notifyListeners();
    await t.pump();
    expect(find.byType(HomeShell), findsOneWidget);

    await t.pumpWidget(const SizedBox());
    lock.dispose();
    state.dispose();
  });
}

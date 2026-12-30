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

void main() {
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

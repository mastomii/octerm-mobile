import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/app_state.dart';
import 'package:octerm_mobile/lock.dart';
import 'package:octerm_mobile/main.dart' show AppScope;
import 'package:octerm_mobile/model.dart';
import 'package:octerm_mobile/ui/home.dart';
import 'package:octerm_mobile/ui/lock_screen.dart';
import 'package:octerm_mobile/ui/servers_page.dart';

class _Fixture extends AppState {
  @override
  void changed() => notifyListeners();
}

Future<void> _show(WidgetTester t, AppState state, Widget page) async {
  await t.pumpWidget(AppScope(state: state, child: LockScope(lock: AppLock(), child: MaterialApp(home: page))));
  await _settle(t);
}

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 600));
}

void main() {
  testWidgets('server actions scroll to Delete in landscape', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(640, 320);
    addTearDown(t.view.reset);
    final state = _Fixture();
    state.db.hosts.add(Host(id: 'h', address: 'web.test'));
    await _show(t, state, const ServersPage());
    await t.tap(find.byIcon(Icons.more_vert_rounded));
    await t.pumpAndSettle();
    await t.drag(find.text('SFTP'), const Offset(0, -280));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    expect(find.text('Delete web.test?'), findsOneWidget);
  });

  testWidgets('a hidden Servers tab leaves Back alone and a removed group returns to root', (t) async {
    final state = _Fixture();
    state.db.groups.add(Group(id: 'g', name: 'Lab'));
    state.db.hosts.add(Host(id: 'h', address: 'web.test', group: 'g'));
    await _show(t, state, const HomeShell());
    await t.tap(find.text('Lab'));
    await _settle(t);
    final route = ModalRoute.of(t.element(find.byType(ServersPage)))!;
    expect(route.popDisposition, RoutePopDisposition.doNotPop);
    await t.tap(find.text('Commands'));
    await _settle(t);
    expect(route.popDisposition, RoutePopDisposition.bubble);
    await t.tap(find.text('Servers'));
    await _settle(t);
    state.deleteGroup('g');
    await _settle(t);
    expect(route.popDisposition, RoutePopDisposition.bubble);
    expect(find.text('web.test'), findsWidgets);
  });
}

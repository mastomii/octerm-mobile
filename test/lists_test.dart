import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/app_state.dart';
import 'package:octerm_mobile/lock.dart';
import 'package:octerm_mobile/main.dart' show AppScope;
import 'package:octerm_mobile/model.dart';
import 'package:octerm_mobile/theme.dart';
import 'package:octerm_mobile/ui/home.dart';
import 'package:octerm_mobile/ui/host_form.dart';
import 'package:octerm_mobile/ui/lock_screen.dart';
import 'package:octerm_mobile/ui/more_page.dart';
import 'package:octerm_mobile/ui/servers_page.dart';
import 'package:octerm_mobile/ui/snippets_page.dart';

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
  test('hints, secondary labels and actions meet 4.5:1 contrast in both themes', () {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance() + 0.05;
      final y = b.computeLuminance() + 0.05;
      return x > y ? x / y : y / x;
    }

    for (final palette in [Pal.light, Pal.dark]) {
      for (final surface in [palette.content, palette.elevated, palette.control, palette.window]) {
        expect(contrast(palette.faint, surface), greaterThanOrEqualTo(4.5));
        expect(contrast(palette.accent, surface), greaterThanOrEqualTo(4.5));
      }
      expect(contrast(palette.onAccent, palette.accent), greaterThanOrEqualTo(4.5));
    }
  });

  testWidgets('long tags, jump labels and group paths fit on narrow displays', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 640);
    addTearDown(t.view.reset);
    final state = _Fixture();
    final name = 'Production' * 8;
    final host = Host(id: 'h', address: 'web.test', jumpHostId: 'j', tags: [name]);
    state.db.hosts.addAll([host, Host(id: 'j', label: name)]);
    state.db.groups.add(Group(id: 'g', name: name));
    await _show(t, state, const ServersPage());
    expect(find.text('web.test'), findsWidgets);
    await _show(t, state, HostForm(host: host..group = 'g'));
    await t.tap(find.text('Login'));
    await t.pumpAndSettle();
    expect(find.text('Jump server'), findsOneWidget);
    await t.tap(find.byTooltip('Show password'));
    await t.pumpAndSettle();
    expect(find.byTooltip('Hide password'), findsOneWidget);
  });

  for (final page in const [ServersPage(), SnippetsPage(), KnownHostsPage()]) {
    testWidgets('${page.runtimeType} resets filters manually and after removing all items', (t) async {
      final state = _Fixture();
      void seed() {
        state.db.hosts.add(Host(id: 'h', address: 'web.test', tags: ['prod']));
        state.db.snippets.add(Snippet(id: 's', label: 'web.test'));
        state.db.knownHosts.add(KnownHost(id: 'k', host: 'web.test', port: 22, keyType: 'test', keyBase64: '', fingerprint: 'fp'));
        state.changed();
      }
      seed();
      await _show(t, state, page);
      await t.enterText(find.byType(TextField), 'other');
      await t.pumpAndSettle();
      expect(find.textContaining('No matching'), findsOneWidget);
      await t.tap(find.text('Clear filters'));
      await t.pumpAndSettle();
      expect(find.text('web.test'), findsWidgets);
      await t.enterText(find.byType(TextField), 'other');
      await t.pumpAndSettle();
      state.db = Db();
      state.changed();
      await t.pumpAndSettle();
      seed();
      await t.pumpAndSettle();
      expect(find.text('web.test'), findsWidgets);
    });
  }

  testWidgets('deleting the last host with a selected tag restores the others', (t) async {
    final state = _Fixture();
    state.db.hosts.add(Host(id: 'a', address: 'a.test', tags: ['prod']));
    state.db.hosts.add(Host(id: 'b', address: 'b.test'));
    await _show(t, state, const ServersPage());
    await t.tap(find.byType(FilterChip));
    await t.pumpAndSettle();
    expect(find.text('b.test'), findsNothing);
    state.deleteHost('a');
    await t.pumpAndSettle();
    expect(find.text('b.test'), findsWidgets);
  });

  testWidgets('empty lists keep their actions reachable in landscape', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(640, 320);
    addTearDown(t.view.reset);
    final state = _Fixture();
    await _show(t, state, const HomeShell());
    await t.tap(find.text('Sessions'));
    await _settle(t);
    await t.ensureVisible(find.text('Go to servers'));
    await t.tap(find.text('Go to servers'));
    await _settle(t);
    await t.ensureVisible(find.text('Add server or group'));
    await t.tap(find.text('Add server or group'));
    await _settle(t);
    expect(find.text('New group'), findsOneWidget);
    expect(find.text('New server'), findsOneWidget);
  });

  testWidgets('tunnel creation offers the required server first', (t) async {
    final state = _Fixture();
    await _show(t, state, const TunnelsPage());
    expect(find.text('New server'), findsOneWidget);
    state.saveHost(Host(id: 'h', address: 'web.test'));
    await _settle(t);
    await t.tap(find.text('New tunnel'));
    await t.pumpAndSettle();
    expect(find.byType(TunnelForm), findsOneWidget);
  });

  testWidgets('server actions scroll to Delete in landscape', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(640, 320);
    addTearDown(t.view.reset);
    final state = _Fixture();
    state.db.hosts.add(Host(id: 'h', address: 'web.test'));
    await _show(t, state, const ServersPage());
    await t.tap(find.byTooltip('Actions for web.test'));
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

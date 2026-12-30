import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/app_state.dart';
import 'package:octerm_mobile/main.dart' show AppScope;
import 'package:octerm_mobile/model.dart';
import 'package:octerm_mobile/ssh/keys.dart';
import 'package:octerm_mobile/ui/host_form.dart';
import 'package:octerm_mobile/ui/keys_page.dart';
import 'package:octerm_mobile/ui/more_page.dart';
import 'package:octerm_mobile/ui/servers_page.dart';

class _Fixture extends AppState {
  @override
  void changed() => notifyListeners();
}

Future<void> _open(WidgetTester t, AppState state, Widget page) async {
  await t.pumpWidget(AppScope(state: state, child: MaterialApp(home: Builder(
    builder: (context) => Scaffold(body: TextButton(
      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
      child: const Text('Open'),
    )),
  ))));
  await t.tap(find.text('Open'));
  await t.pumpAndSettle();
}

Finder _field(String label) => find.byWidgetPredicate((w) => w is TextField && w.decoration?.labelText == label);

void main() {
  testWidgets('import fills a matching backup placeholder once and preserves its links', (t) async {
    final state = _Fixture();
    final generated = (await t.runAsync(() => generateEd25519()))!;
    state.db.keys.add(SshKey(id: 'key', label: 'Work', fingerprint: generated.fingerprint, created: 123));
    state.db.groups.add(Group(id: 'g', keyId: 'key'));
    state.db.hosts.add(Host(id: 'a', group: 'g'));
    await _open(t, state, ImportKeyPage(initial: generated.private));
    await t.tap(find.text('Import'));
    await t.pumpAndSettle();
    final saved = state.db.keys.single;
    expect(saved.id, 'key');
    expect(saved.created, 123);
    expect(saved.label, 'Work');
    expect(saved.private, generated.private);
    expect(state.db.effective(state.db.hosts.single).keyId, saved.id);
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    await t.tap(find.text('Import'));
    await t.pumpAndSettle();
    expect(find.text('This key is already in your list.'), findsOneWidget);
    expect(state.db.keys.single, same(saved));
  });

  testWidgets('key deletion counts inherited users while excluding overrides', (t) async {
    final state = _Fixture();
    state.db.keys.add(SshKey(id: 'key', label: 'Main'));
    state.db.groups.add(Group(id: 'g', keyId: 'key'));
    state.db.groups.add(Group(id: 'child', parent: 'g'));
    state.db.hosts.addAll([
      Host(id: 'a', address: 'a.test', group: 'child'),
      Host(id: 'b', address: 'b.test', group: 'child', keyId: 'other'),
      Host(id: 'c', address: 'c.test', keyId: 'key'),
    ]);
    await _open(t, state, const KeyDetail(keyId: 'key'));
    expect(find.text('Used by a.test, c.test'), findsOneWidget);
    await t.tap(find.byTooltip('Delete key'));
    await t.pumpAndSettle();
    expect(find.textContaining('2 servers and 1 group'), findsOneWidget);
  });

  test('port bounds account for inheritance and automatic bind ports', () {
    expect(validPort('0'), isFalse);
    expect(validPort('0', allowZero: true), isTrue);
    expect(validPort('65535'), isTrue);
    for (final value in ['-1', '', '65536', '0x16', 'invalid', '1' * 100]) {
      expect(validPort(value), isFalse);
    }
  });

  testWidgets('new host validates the port before Next and saves blank as inherited', (t) async {
    final state = _Fixture();
    await _open(t, state, const HostForm());
    await t.enterText(_field('Address'), 'web.test');
    await t.enterText(_field('Port'), '65536');
    await t.tap(find.text('Next: Login'));
    await t.pumpAndSettle();
    expect(find.textContaining('Enter a port'), findsOneWidget);
    await t.enterText(_field('Port'), '');
    await t.tap(find.text('Next: Login'));
    await t.pumpAndSettle();
    await t.tap(find.text('Next: Advanced'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(state.db.hosts.single.port, 0);
  });

  testWidgets('invalid group port cannot be saved', (t) async {
    final state = _Fixture();
    await _open(t, state, GroupForm(group: Group(id: 'g', name: 'Lab')));
    await t.enterText(_field('Port'), '-1');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.textContaining('Enter a port'), findsOneWidget);
    expect(state.db.groups, isEmpty);
  });

  testWidgets('an invalid default leaves the previous port intact', (t) async {
    final state = _Fixture();
    state.settings.defaultPort = 2222;
    await _open(t, state, const SettingsPage());
    await t.scrollUntilVisible(find.text('Port'), 200);
    await t.tap(find.text('Port'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '70000');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(state.settings.defaultPort, 2222);
    expect(find.textContaining('Enter a port'), findsOneWidget);
  });

  testWidgets('tunnel allows automatic bind but not a zero destination', (t) async {
    final state = _Fixture();
    state.db.hosts.add(Host(id: 'h', address: 'web.test'));
    await _open(t, state, TunnelForm(pf: PortForward(id: 'p', hostId: 'h', bindPort: 0, destPort: 0)));
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.textContaining('Enter a destination port'), findsOneWidget);
    expect(state.db.portForwards, isEmpty);
  });

  test('new servers inherit ports without changing an existing explicit 22', () {
    final db = Db();
    db.settings.defaultPort = 2222;
    db.groups.add(Group(id: 'g', port: 2022));
    final host = Host.blank();
    expect(db.effective(host).port, 2222);
    host.group = 'g';
    expect(db.effective(host).port, 2022);
    final saved = Host.fromJson({...host.toJson(), 'port': 22});
    expect(db.effective(saved).port, 22);
  });

  test('quick connect rejects missing hosts and invalid ports', () {
    for (final value in ['', '@host', 'ops@', 'host:', 'host:abc', 'host:0', 'host:65536', 'host:${"9" * 100}', 'ops@:22', '[host]:22', 'host name', 'host:22:22', 'ssh://host']) {
      expect(quickConnectHost(Db(), value), isNull, reason: value);
    }
  });

  test('quick connect handles bare and bracketed IPv6', () {
    final db = Db();
    final server = quickConnectHost(db, 'ssh ops@[2001:db8::1]:65535')!;
    expect(server.address, '2001:db8::1');
    expect(server.endpoint, 'ops@[2001:db8::1]:65535');
    expect(quickConnectHost(db, '::1')!.address, '::1');
    expect(db.effective(quickConnectHost(db, '[::1]')!).port, 22);
  });

  test('quick connect reuses matching inherited endpoints and honors defaults', () {
    final db = Db();
    db.settings.defaultPort = 2222;
    db.groups.add(Group(id: 'g', username: 'ops', port: 2022));
    final saved = Host(id: 'h', address: 'web.test', group: 'g', port: 0);
    db.hosts.add(saved);
    expect(quickConnectHost(db, 'ops@WEB.test:2022'), same(saved));
    expect(quickConnectHost(db, 'other@web.test:2022'), isNot(same(saved)));
    expect(db.effective(quickConnectHost(db, 'web.test')!).port, 2222);
  });
}

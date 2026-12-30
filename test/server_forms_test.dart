import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/model.dart';
import 'package:octerm_mobile/ui/servers_page.dart';

void main() {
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
